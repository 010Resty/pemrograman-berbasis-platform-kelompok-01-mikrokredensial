import type { UploadKind } from "./upload.service";

/**
 * Preset optimasi per jenis gambar — SATU-SATUNYA tempat angka batas dan
 * kualitas didefinisikan (jangan sebar di controller/frontend).
 * Kualitas dapat dioverride via env `IMAGE_QUALITY_<KIND>` (1–100),
 * mis. `IMAGE_QUALITY_COVER=75`.
 */
export interface ImagePreset {
  /** Lebar maksimum px; lebih besar dikecilkan proporsional (tanpa crop). */
  maxWidth: number;
  /** Kualitas WebP 1–100. */
  quality: number;
  /** Kualitas kanal alfa untuk gambar transparan. */
  alphaQuality: number;
}

const envQuality = (kind: string, suffix: string, fallback: number): number => {
  const raw = Number(process.env[`IMAGE_QUALITY_${kind.toUpperCase()}${suffix}`]);
  if (Number.isInteger(raw) && raw >= 1 && raw <= 100) return raw;
  return fallback;
};

const PRESETS: Record<string, { maxWidth: number; quality: number; alphaQuality: number }> = {
  cover: { maxWidth: 1600, quality: 80, alphaQuality: 90 },
  image: { maxWidth: 1200, quality: 80, alphaQuality: 90 },
  profile_cover: { maxWidth: 1200, quality: 80, alphaQuality: 90 },
  avatar: { maxWidth: 256, quality: 82, alphaQuality: 90 },
  applicant_image: { maxWidth: 1200, quality: 78, alphaQuality: 90 },
  payment_proof: { maxWidth: 1200, quality: 78, alphaQuality: 90 },
  // Tanda tangan: kecil namun tajam; alfa dipertahankan (PNG transparan).
  signature: { maxWidth: 800, quality: 88, alphaQuality: 95 },
};

export const getImagePreset = (kind: UploadKind | string): ImagePreset => {
  const base = PRESETS[kind] ?? { maxWidth: 1200, quality: 80, alphaQuality: 90 };
  return {
    maxWidth: base.maxWidth,
    quality: envQuality(kind, "", base.quality),
    alphaQuality: envQuality(kind, "_ALPHA", base.alphaQuality),
  };
};

/** Lebar varian responsif yang dibuat saat unggah (hanya yang < lebar asli). */
export const RESPONSIVE_WIDTHS = [320, 480, 800, 1200, 1600] as const;

/** Batas dimensi anti decompression-bomb (dicek SEBELUM decode penuh). */
export const getMaxSidePixels = (): number => {
  const raw = Number(process.env.IMAGE_MAX_SIDE_PIXELS ?? "8000");
  if (Number.isInteger(raw) && raw >= 512 && raw <= 30000) return raw;
  return 8000;
};
