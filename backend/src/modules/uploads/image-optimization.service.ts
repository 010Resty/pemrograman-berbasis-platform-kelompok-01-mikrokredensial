import sharp from "sharp";
import { UploadValidationError } from "./upload.service";
import type { UploadKind } from "./upload.service";
import { RESPONSIVE_WIDTHS, getImagePreset, getMaxSidePixels } from "./image-presets";

/**
 * Image Optimization Engine terpusat ARISTOTELES.
 * SATU-SATUNYA jalur optimasi gambar: dipanggil dari `saveUpload()`
 * setelah validasi MIME/magic-bytes, sebelum byte ditulis ke disk.
 *
 * Kebijakan:
 * - GIF animasi (multi-frame) dilewati utuh — animasi tidak boleh hilang.
 * - PNG/WebP transparan dikonversi ke WebP dengan alfa dipertahankan.
 * - Tidak ada upscale, tidak ada crop (resize `fit: inside` proporsional).
 * - EXIF orientation dinormalisasi (`.rotate()`), metadata lain dibuang.
 * - SVG tidak pernah sampai sini (bukan allowlist kind mana pun).
 * - Gagal di titik mana pun = lempar sebelum ada file tertulis (tanpa yatim).
 */

/** Jenis upload yang melewati pipeline gambar (PDF/audio tidak disentuh). */
const IMAGE_KINDS: ReadonlySet<string> = new Set([
  "image",
  "cover",
  "avatar",
  "profile_cover",
  "applicant_image",
  "payment_proof",
  "signature",
]);

export const isImageKind = (kind: UploadKind | string): boolean =>
  IMAGE_KINDS.has(kind);

export interface OptimizedImage {
  /** Byte siap simpan (hasil optimasi, atau asli bila dilewati). */
  buffer: Buffer;
  /** MIME final (`image/webp` bila dioptimasi, asli bila dilewati). */
  mimeType: string;
  /** Dimensi asli sebelum optimasi. */
  originalWidth: number;
  originalHeight: number;
  /** Dimensi hasil akhir. */
  width: number;
  height: number;
  /** True bila berkas disimpan apa adanya (mis. GIF animasi). */
  skipped: boolean;
}

/**
 * Optimasi satu gambar. Melempar UploadValidationError bila dimensi
 * melebihi batas anti decompression-bomb atau berkas rusak.
 */
export const optimizeImage = async (
  input: Buffer,
  kind: UploadKind,
  detectedMime: string
): Promise<OptimizedImage> => {
  let meta: sharp.Metadata;
  try {
    // Metadata hanya membaca header (murah) — aman sebagai gerbang pertama.
    meta = await sharp(input).metadata();
  } catch {
    throw new UploadValidationError(
      "IMAGE_PROCESS_FAILED",
      "Berkas gambar rusak dan tidak dapat diproses."
    );
  }
  const originalWidth = meta.width ?? 0;
  const originalHeight = meta.height ?? 0;
  if (!originalWidth || !originalHeight) {
    throw new UploadValidationError(
      "IMAGE_PROCESS_FAILED",
      "Dimensi gambar tidak terbaca."
    );
  }

  const maxSide = getMaxSidePixels();
  if (originalWidth > maxSide || originalHeight > maxSide) {
    throw new UploadValidationError(
      "IMAGE_DIMENSIONS_TOO_LARGE",
      `Dimensi gambar melebihi batas ${maxSide}px — perkecil dahulu.`
    );
  }

  // Gambar animasi (multi-frame: GIF/APNG/WebP animasi) dilewati utuh:
  // re-encode hanya menyimpan frame pertama.
  const pages = meta.pages ?? 1;
  if (pages > 1) {
    return {
      buffer: input,
      mimeType: detectedMime,
      originalWidth,
      originalHeight,
      width: originalWidth,
      height: originalHeight,
      skipped: true,
    };
  }

  const preset = getImagePreset(kind);
  const targetWidth = Math.min(originalWidth, preset.maxWidth);

  let pipeline = sharp(input).rotate();
  if (kind === "signature") {
    // Pangkas margin putih/transparan agar coretan mengisi bingkai
    // (tanda tangan kecil di kertas besar tidak lagi menyusut).
    pipeline = pipeline.trim();
  }
  if (targetWidth < originalWidth) {
    pipeline = pipeline.resize({
      width: targetWidth,
      fit: "inside",
      withoutEnlargement: true,
    });
  }
  let out: Buffer;
  try {
    out = await pipeline
      .webp({ quality: preset.quality, alphaQuality: preset.alphaQuality })
      .toBuffer();
  } catch {
    throw new UploadValidationError(
      "IMAGE_PROCESS_FAILED",
      "Berkas gambar rusak dan tidak dapat diproses."
    );
  }

  // Verifikasi hasil sebelum dipakai: dimensi dan isi harus valid.
  let outMeta: sharp.Metadata;
  try {
    outMeta = await sharp(out).metadata();
  } catch {
    throw new UploadValidationError(
      "IMAGE_PROCESS_FAILED",
      "Hasil optimasi tidak valid."
    );
  }
  if (!outMeta.width || !outMeta.height || out.length === 0) {
    throw new UploadValidationError(
      "IMAGE_PROCESS_FAILED",
      "Hasil optimasi tidak valid."
    );
  }

  return {
    buffer: out,
    mimeType: "image/webp",
    originalWidth,
    originalHeight,
    width: outMeta.width,
    height: outMeta.height,
    skipped: false,
  };
};

export interface ResponsiveVariant {
  width: number;
  buffer: Buffer;
}

/**
 * Varian kecil untuk srcset: hanya lebar di bawah lebar asli (tanpa upscale),
 * format + kualitas mengikuti preset. Varian yang gagal dibuat dilewati —
 * file utama tidak terpengaruh.
 */
export const buildResponsiveVariants = async (
  input: Buffer,
  kind: UploadKind,
  fullWidth: number
): Promise<ResponsiveVariant[]> => {
  const preset = getImagePreset(kind);
  const targets = RESPONSIVE_WIDTHS.filter((w) => w < fullWidth);
  const out: ResponsiveVariant[] = [];
  for (const w of targets) {
    try {
      const buf = await sharp(input)
        .rotate()
        .resize({ width: w, fit: "inside", withoutEnlargement: true })
        .webp({ quality: preset.quality, alphaQuality: preset.alphaQuality })
        .toBuffer();
      const meta = await sharp(buf).metadata();
      if (buf.length > 0 && meta.width === w) out.push({ width: w, buffer: buf });
    } catch {
      // Varian gagal = lewati; file utama tetap tersimpan.
    }
  }
  return out;
};
