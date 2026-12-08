import { execFile } from 'node:child_process'
import { existsSync } from 'node:fs'
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

export const MIN_VIDEO_COMPRESS_BYTES = 2 * 1024 * 1024
const VIDEO_COMPRESS_SAVINGS_RATIO = 0.9
const FFMPEG_TIMEOUT_MS = 60_000

const RECOMPRESSIBLE_VIDEO_MIMES = new Set([
    'video/mp4',
    'video/quicktime',
    'video/webm',
    'video/x-m4v',
    'video/m4v',
    'video/x-matroska',
    'video/mpeg',
    'video/3gpp',
    'video/3gpp2',
    'video/x-msvideo',
])

export type VideoUploadPayload = {
    filename: string
    content: string
    mimeType: string
}

export function isRecompressibleVideoMime(mimeType: string): boolean {
    return RECOMPRESSIBLE_VIDEO_MIMES.has(mimeType.toLowerCase())
}

export function compressedVideoFilename(original: string): string {
    const dot = original.lastIndexOf('.')
    const stem = dot > 0 ? original.slice(0, dot) : original
    return `${stem}.mp4`
}

function safeExtension(filename: string): string {
    const dot = filename.lastIndexOf('.')
    if (dot <= 0) return 'bin'
    const ext = filename.slice(dot + 1).toLowerCase().replace(/[^a-z0-9]/g, '')
    return ext.length > 0 && ext.length <= 8 ? ext : 'bin'
}

export function resolveFfmpegPath(env: NodeJS.ProcessEnv = process.env): string {
    const override = env.HAPI_FFMPEG_PATH?.trim()
    if (override) return override
    // launchd-managed hubs often omit Homebrew paths from PATH.
    for (const candidate of ['/opt/homebrew/bin/ffmpeg', '/usr/local/bin/ffmpeg', '/usr/bin/ffmpeg']) {
        if (existsSync(candidate)) {
            return candidate
        }
    }
    return 'ffmpeg'
}

function runFfmpeg(ffmpegPath: string, inputPath: string, outputPath: string): Promise<void> {
    return new Promise((resolve, reject) => {
        execFile(
            ffmpegPath,
            [
                '-y',
                '-i', inputPath,
                '-map', '0:v:0',
                '-map', '0:a:0?',
                '-vf', "scale='min(1280,iw)':'min(1280,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2",
                '-c:v', 'libx264',
                '-preset', 'veryfast',
                '-crf', '26',
                '-pix_fmt', 'yuv420p',
                '-c:a', 'aac',
                '-b:a', '96k',
                '-movflags', '+faststart',
                outputPath,
            ],
            { timeout: FFMPEG_TIMEOUT_MS, maxBuffer: 4 * 1024 * 1024 },
            (error) => {
                if (error) {
                    reject(error)
                    return
                }
                resolve()
            },
        )
    })
}

/**
 * Best-effort server-side video transcoding for uploads (primarily Web/desktop
 * uploads where browsers lack native hardware MP4 encoders).
 *
 * Skips small clips (< 2 MB) and non-video MIME types, only replaces the
 * original when H.264 720p MP4 saves at least 10%, and fails open to the
 * original payload if ffmpeg is unavailable or transcoding fails.
 */
export async function compressVideoUploadIfHelpful(
    payload: VideoUploadPayload,
    options: {
        minBytes?: number
        ffmpegPath?: string
        transcode?: (ffmpegPath: string, inputPath: string, outputPath: string) => Promise<void>
    } = {},
): Promise<VideoUploadPayload> {
    if (!isRecompressibleVideoMime(payload.mimeType)) {
        return payload
    }

    const minBytes = options.minBytes ?? MIN_VIDEO_COMPRESS_BYTES
    const inputBytes = Buffer.from(payload.content, 'base64')
    if (inputBytes.length < minBytes) {
        return payload
    }

    let workDir: string | null = null
    try {
        workDir = await mkdtemp(join(tmpdir(), 'hapi-video-'))
        const inputPath = join(workDir, `input.${safeExtension(payload.filename)}`)
        const outputPath = join(workDir, 'output.mp4')
        await writeFile(inputPath, inputBytes)

        const ffmpegPath = options.ffmpegPath ?? resolveFfmpegPath()
        const transcode = options.transcode ?? runFfmpeg
        await transcode(ffmpegPath, inputPath, outputPath)

        const outputBytes = await readFile(outputPath)
        if (outputBytes.length === 0 || outputBytes.length >= inputBytes.length * VIDEO_COMPRESS_SAVINGS_RATIO) {
            return payload
        }

        return {
            filename: compressedVideoFilename(payload.filename),
            content: outputBytes.toString('base64'),
            mimeType: 'video/mp4',
        }
    } catch {
        return payload
    } finally {
        if (workDir) {
            await rm(workDir, { recursive: true, force: true }).catch(() => {})
        }
    }
}
