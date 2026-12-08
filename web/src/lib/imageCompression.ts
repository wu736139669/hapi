/**
 * Client-side visually lossless JPEG compression for uploaded static images.
 *
 * Keeps original pixel resolution (no downscaling), flattens any alpha channel
 * onto a white background, honors EXIF orientation, and replaces the original
 * only when the encoded JPEG is strictly smaller (or when the original exceeds
 * `maxBytes` and the JPEG fits). Animated GIFs, SVGs, and non-image files pass
 * through untouched.
 */

export const IMAGE_COMPRESS_JPEG_QUALITY = 0.92

const RECOMPRESSIBLE_IMAGE_MIMES = new Set([
    'image/jpeg',
    'image/jpg',
    'image/png',
    'image/webp',
    'image/heic',
    'image/heif',
    'image/bmp',
])

export function isRecompressibleImageMime(mimeType: string): boolean {
    return RECOMPRESSIBLE_IMAGE_MIMES.has(mimeType.toLowerCase())
}

/**
 * Swap a filename's extension to `.jpg` after JPEG re-encoding so the on-disk
 * filename matches the actual bytes (a leading dot like `.hidden` is not an
 * extension).
 */
export function compressedJpegFilename(original: string): string {
    const dot = original.lastIndexOf('.')
    const stem = dot > 0 ? original.slice(0, dot) : original
    return `${stem}.jpg`
}

function canvasToJpegBlob(canvas: HTMLCanvasElement, quality: number): Promise<Blob | null> {
    return new Promise((resolve) => {
        if (typeof canvas.toBlob !== 'function') {
            resolve(null)
            return
        }
        canvas.toBlob((blob) => resolve(blob), 'image/jpeg', quality)
    })
}

export async function compressImageForUpload(
    file: File,
    options: { maxBytes?: number; quality?: number } = {},
): Promise<File> {
    const mimeType = file.type || ''
    if (!isRecompressibleImageMime(mimeType) || file.size === 0) {
        return file
    }
    if (typeof createImageBitmap !== 'function' || typeof document === 'undefined') {
        return file
    }

    let bitmap: ImageBitmap
    try {
        bitmap = await createImageBitmap(file, { imageOrientation: 'from-image' })
    } catch {
        return file
    }

    const canvas = document.createElement('canvas')
    try {
        const width = bitmap.width
        const height = bitmap.height
        if (width <= 0 || height <= 0) {
            return file
        }
        canvas.width = width
        canvas.height = height
        const context = canvas.getContext('2d')
        if (!context) {
            return file
        }
        // Flatten any transparency onto an opaque white background.
        context.fillStyle = '#ffffff'
        context.fillRect(0, 0, width, height)
        context.drawImage(bitmap, 0, 0, width, height)

        const blob = await canvasToJpegBlob(canvas, options.quality ?? IMAGE_COMPRESS_JPEG_QUALITY)
        if (!blob || blob.size === 0 || blob.type !== 'image/jpeg') {
            return file
        }

        const exceedsCap = options.maxBytes !== undefined && file.size > options.maxBytes
        if (blob.size >= file.size && !exceedsCap) {
            return file
        }
        if (options.maxBytes !== undefined && blob.size > options.maxBytes) {
            return file
        }

        return new File([blob], compressedJpegFilename(file.name), {
            type: 'image/jpeg',
            lastModified: file.lastModified,
        })
    } catch {
        return file
    } finally {
        bitmap.close()
        canvas.width = 0
        canvas.height = 0
    }
}
