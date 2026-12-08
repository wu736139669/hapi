import { afterEach, describe, expect, it, vi } from 'vitest'
import {
    IMAGE_COMPRESS_JPEG_QUALITY,
    compressedJpegFilename,
    compressImageForUpload,
    isRecompressibleImageMime,
} from './imageCompression'

function mockCanvasEnvironment(options: {
    width: number
    height: number
    encodedBytes: Uint8Array<ArrayBuffer> | null
    encodedType?: string
}) {
    const close = vi.fn()
    const createImageBitmap = vi.fn(async () => ({
        width: options.width,
        height: options.height,
        close,
    }))
    vi.stubGlobal('createImageBitmap', createImageBitmap)

    const fillRect = vi.fn()
    const drawImage = vi.fn()
    const context = {
        fillStyle: '',
        fillRect,
        drawImage,
    }
    const toBlob = vi.fn((callback: (blob: Blob | null) => void, _type?: string, _quality?: number) => {
        if (!options.encodedBytes) {
            callback(null)
            return
        }
        callback(new Blob([options.encodedBytes], { type: options.encodedType ?? 'image/jpeg' }))
    })
    const canvas = {
        width: 0,
        height: 0,
        getContext: vi.fn(() => context),
        toBlob,
    }
    const originalCreateElement = document.createElement.bind(document)
    const createElementSpy = vi.spyOn(document, 'createElement').mockImplementation((tagName: string) => {
        if (tagName === 'canvas') {
            return canvas as unknown as HTMLCanvasElement
        }
        return originalCreateElement(tagName)
    })

    return { createImageBitmap, close, context, fillRect, drawImage, toBlob, canvas, createElementSpy }
}

describe('imageCompression', () => {
    afterEach(() => {
        vi.restoreAllMocks()
        vi.unstubAllGlobals()
    })

    it('identifies recompressible static raster image MIME types', () => {
        expect(isRecompressibleImageMime('image/png')).toBe(true)
        expect(isRecompressibleImageMime('image/JPEG')).toBe(true)
        expect(isRecompressibleImageMime('image/webp')).toBe(true)
        expect(isRecompressibleImageMime('image/heic')).toBe(true)
        expect(isRecompressibleImageMime('image/bmp')).toBe(true)

        expect(isRecompressibleImageMime('image/gif')).toBe(false)
        expect(isRecompressibleImageMime('image/svg+xml')).toBe(false)
        expect(isRecompressibleImageMime('application/pdf')).toBe(false)
    })

    it('swaps filename extension to .jpg', () => {
        expect(compressedJpegFilename('shot.png')).toBe('shot.jpg')
        expect(compressedJpegFilename('IMG_0001.HEIC')).toBe('IMG_0001.jpg')
        expect(compressedJpegFilename('photo.jpg')).toBe('photo.jpg')
        expect(compressedJpegFilename('archive.tar.png')).toBe('archive.tar.jpg')
        expect(compressedJpegFilename('noext')).toBe('noext.jpg')
        expect(compressedJpegFilename('.hidden')).toBe('.hidden.jpg')
    })

    it('re-encodes PNG at original resolution on white background as q=0.92 JPEG when smaller', async () => {
        const env = mockCanvasEnvironment({
            width: 2880,
            height: 1800,
            encodedBytes: new Uint8Array(200),
        })
        const original = new File([new Uint8Array(1000)], 'screenshot.png', {
            type: 'image/png',
            lastModified: 12345,
        })

        const result = await compressImageForUpload(original)

        expect(env.createImageBitmap).toHaveBeenCalledWith(original, { imageOrientation: 'from-image' })
        expect(env.context.fillStyle).toBe('#ffffff')
        expect(env.fillRect).toHaveBeenCalledWith(0, 0, 2880, 1800)
        expect(env.drawImage).toHaveBeenCalledWith(expect.objectContaining({ width: 2880, height: 1800 }), 0, 0, 2880, 1800)
        expect(env.toBlob).toHaveBeenCalledWith(expect.any(Function), 'image/jpeg', IMAGE_COMPRESS_JPEG_QUALITY)
        expect(env.close).toHaveBeenCalledTimes(1)
        expect(result.name).toBe('screenshot.jpg')
        expect(result.type).toBe('image/jpeg')
        expect(result.size).toBe(200)
        expect(result.lastModified).toBe(12345)
    })

    it('keeps the original file when JPEG re-encoding does not reduce size', async () => {
        mockCanvasEnvironment({
            width: 800,
            height: 600,
            encodedBytes: new Uint8Array(1200),
        })
        const original = new File([new Uint8Array(1000)], 'already-small.jpg', { type: 'image/jpeg' })

        const result = await compressImageForUpload(original)

        expect(result).toBe(original)
    })

    it('leaves GIF and non-image files untouched without decoding', async () => {
        const env = mockCanvasEnvironment({
            width: 400,
            height: 400,
            encodedBytes: new Uint8Array(10),
        })
        const gif = new File([new Uint8Array(500)], 'anim.gif', { type: 'image/gif' })
        const pdf = new File([new Uint8Array(500)], 'doc.pdf', { type: 'application/pdf' })

        expect(await compressImageForUpload(gif)).toBe(gif)
        expect(await compressImageForUpload(pdf)).toBe(pdf)
        expect(env.createImageBitmap).not.toHaveBeenCalled()
    })

    it('falls back to original when decoding fails', async () => {
        vi.stubGlobal('createImageBitmap', vi.fn(async () => {
            throw new Error('decode failed')
        }))
        const original = new File([new Uint8Array(500)], 'broken.png', { type: 'image/png' })

        expect(await compressImageForUpload(original)).toBe(original)
    })

    it('wires compressed JPEG name, MIME type, bytes, and size through attachmentAdapter', async () => {
        mockCanvasEnvironment({
            width: 1920,
            height: 1080,
            encodedBytes: new Uint8Array([0xff, 0xd8, 0xff, 0xd9]),
        })
        const { createAttachmentAdapter } = await import('./attachmentAdapter')
        const uploadFile = vi.fn(async () => ({ success: true, path: '/uploads/shot.jpg' }))
        const adapter = createAttachmentAdapter({ uploadFile } as never, 'session-1')
        const png = new File([new Uint8Array(500)], 'shot.png', { type: 'image/png' })

        const emitted: import('@assistant-ui/react').PendingAttachment[] = []
        for await (const pending of adapter.add({ file: png }) as AsyncIterable<import('@assistant-ui/react').PendingAttachment>) {
            emitted.push(pending)
        }

        expect(uploadFile).toHaveBeenCalledWith(
            'session-1',
            'shot.jpg',
            '/9j/2Q==',
            'image/jpeg',
            expect.any(String),
        )
        const ready = emitted.at(-1)!
        expect(ready.name).toBe('shot.jpg')
        expect(ready.contentType).toBe('image/jpeg')

        const sent = await adapter.send(ready)
        const payload = JSON.parse((sent.content[0] as { text: string }).text) as {
            __attachmentMetadata: { filename: string; mimeType: string; size: number }
        }
        expect(payload.__attachmentMetadata).toMatchObject({
            filename: 'shot.jpg',
            mimeType: 'image/jpeg',
            size: 4,
        })
    })
})
