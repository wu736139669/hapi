import { writeFile } from 'node:fs/promises'
import { describe, expect, it, vi } from 'bun:test'
import {
    compressedVideoFilename,
    compressVideoUploadIfHelpful,
    isRecompressibleVideoMime,
} from './videoCompression'

describe('videoCompression', () => {
    it('recognizes recompressible video MIME types', () => {
        expect(isRecompressibleVideoMime('video/mp4')).toBe(true)
        expect(isRecompressibleVideoMime('video/quicktime')).toBe(true)
        expect(isRecompressibleVideoMime('video/WEBM')).toBe(true)
        expect(isRecompressibleVideoMime('image/png')).toBe(false)
        expect(isRecompressibleVideoMime('application/pdf')).toBe(false)
    })

    it('swaps filename extension to .mp4', () => {
        expect(compressedVideoFilename('demo.mov')).toBe('demo.mp4')
        expect(compressedVideoFilename('screen.recording.webm')).toBe('screen.recording.mp4')
        expect(compressedVideoFilename('clip')).toBe('clip.mp4')
        expect(compressedVideoFilename('.hidden')).toBe('.hidden.mp4')
    })

    it('skips non-video uploads and videos below minBytes without invoking transcode', async () => {
        const transcode = vi.fn()
        const smallVideo = {
            filename: 'tiny.mov',
            content: Buffer.alloc(100).toString('base64'),
            mimeType: 'video/quicktime',
        }
        const pdf = {
            filename: 'doc.pdf',
            content: Buffer.alloc(1000).toString('base64'),
            mimeType: 'application/pdf',
        }

        expect(await compressVideoUploadIfHelpful(smallVideo, { minBytes: 500, transcode })).toBe(smallVideo)
        expect(await compressVideoUploadIfHelpful(pdf, { minBytes: 10, transcode })).toBe(pdf)
        expect(transcode).not.toHaveBeenCalled()
    })

    it('replaces video payload when transcoded MP4 is at least 10% smaller', async () => {
        const original = {
            filename: 'recording.mov',
            content: Buffer.alloc(1000, 1).toString('base64'),
            mimeType: 'video/quicktime',
        }
        const compressedBytes = Buffer.from([0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70])
        const transcode = vi.fn(async (_ffmpeg: string, _input: string, output: string) => {
            await writeFile(output, compressedBytes)
        })

        const result = await compressVideoUploadIfHelpful(original, { minBytes: 500, transcode })

        expect(transcode).toHaveBeenCalledTimes(1)
        expect(result).toEqual({
            filename: 'recording.mp4',
            content: compressedBytes.toString('base64'),
            mimeType: 'video/mp4',
        })
    })

    it('keeps original when transcoded output saves less than 10% or transcode fails', async () => {
        const original = {
            filename: 'already-small.mp4',
            content: Buffer.alloc(1000, 1).toString('base64'),
            mimeType: 'video/mp4',
        }
        const barelySmaller = vi.fn(async (_ffmpeg: string, _input: string, output: string) => {
            await writeFile(output, Buffer.alloc(950, 2))
        })
        expect(await compressVideoUploadIfHelpful(original, { minBytes: 500, transcode: barelySmaller })).toBe(original)

        const failing = vi.fn(async () => {
            throw new Error('ffmpeg not found')
        })
        expect(await compressVideoUploadIfHelpful(original, { minBytes: 500, transcode: failing })).toBe(original)
    })
})
