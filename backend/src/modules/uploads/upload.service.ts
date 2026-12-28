import { createHash, randomUUID } from "node:crypto";
import { promises as fs } from "node:fs";
import path from "node:path";
import { z } from "zod";
import { asc, eq } from "drizzle-orm";
import { db } from "../../db";
import { auditLogs, courses, fileVariants, files } from "../../db/schema";
import {
  buildResponsiveVariants,
  isImageKind,
  optimizeImage,
} from "./image-optimization.service";

export type UploadKind =
  | "image"
  | "audio"
  | "pdf"
  | "cover"
  | "assignment"
  | "applicant_image"
  | "applicant_cv"
  | "payment_proof"
  | "avatar"
  | "profile_cover"
  | "signature";

const KIND_MIMES: Record<UploadKind, string[]> = {
  image: ["image/jpeg", "image/png", "image/webp", "image/gif"],
  cover: ["image/jpeg", "image/png", "image/webp", "image/gif"],
  audio: ["audio/mpeg", "audio/ogg", "audio/wav", "audio/x-wav"],
  pdf: ["application/pdf"],
  assignment: ["application/pdf"],
  // Berkas pengajuan instruktur (pendaftar belum punya akun).
  // Serve dibatasi admin (lihat resolveFileForServe + serveFile).
  applicant_image: ["image/jpeg", "image/png", "image/webp"],
  applicant_cv: ["application/pdf"],
  /** Bukti bayar QRIS (gambar saja, maks 5MB, pemilik + admin). */
  payment_proof: ["image/jpeg", "image/png", "image/webp"],
  /** Foto profil (gambar saja, maks 2MB, publik seperti cover). */
  avatar: ["image/jpeg", "image/png", "image/webp"],
  /** Sampul banner profil (gambar saja, maks 4MB, publik). */
  profile_cover: ["image/jpeg", "image/png", "image/webp"],
  /** Tanda tangan instruktur (gambar saja, maks 2MB, publik seperti avatar). */
  signature: ["image/jpeg", "image/png", "image/webp"],
};

// Batas diselaraskan dengan editor frontend (gambar 4MB, audio 8MB, PDF 8-10MB).
// Pengajuan instruktur ikut batas form publik: foto 2MB, CV 5MB.
const KIND_MAX_BYTES: Record<UploadKind, number> = {
  image: 4 * 1024 * 1024,
  cover: 4 * 1024 * 1024,
  audio: 8 * 1024 * 1024,
  pdf: 10 * 1024 * 1024,
  assignment: 10 * 1024 * 1024,
  applicant_image: 2 * 1024 * 1024,
  applicant_cv: 5 * 1024 * 1024,
  payment_proof: 5 * 1024 * 1024,
  avatar: 2 * 1024 * 1024,
  profile_cover: 4 * 1024 * 1024,
  signature: 2 * 1024 * 1024,
};

const MIME_EXT: Record<string, string> = {
  "image/jpeg": ".jpg",
  "image/png": ".png",
  "image/webp": ".webp",
  "image/gif": ".gif",
  "audio/mpeg": ".mp3",
  "audio/ogg": ".ogg",
  "audio/wav": ".wav",
  "audio/x-wav": ".wav",
  "application/pdf": ".pdf",
};

export const uploadBodySchema = z.object({
  filename: z.string().trim().min(1).max(255),
  mimeType: z.string().trim().min(1).max(100),
  kind: z.enum([
    "image",
    "audio",
    "pdf",
    "cover",
    "assignment",
    "applicant_image",
    "applicant_cv",
    "payment_proof",
    "avatar",
    "profile_cover",
    "signature",
  ]),
  // Base64 mentah atau dataURL (prefix dipotong otomatis).
  data: z.string().min(1).max(20 * 1024 * 1024),
});

export class UploadValidationError extends Error {
  readonly code: string;
  constructor(code: string, message: string) {
    super(message);
    this.name = "UploadValidationError";
    this.code = code;
  }
}

/** Deteksi tipe dari magic bytes — tanpa dependensi tambahan. */
function detectMime(buf: Buffer): string | null {
  const head = (n: number) => buf.subarray(0, n);
  const eq = (sig: number[], off = 0) =>
    sig.every((b, i) => buf[i + off] === b);

  if (eq([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) return "image/png";
  if (eq([0xff, 0xd8, 0xff])) return "image/jpeg";
  if (eq([0x47, 0x49, 0x46, 0x38])) return "image/gif";
  if (eq([0x52, 0x49, 0x46, 0x46]) && eq([0x57, 0x45, 0x42, 0x50], 8)) return "image/webp";
  if (eq([0x49, 0x44, 0x33])) return "audio/mpeg";
  if (buf.length >= 2 && (buf[0] & 0xff) === 0xff && (buf[1] & 0xe0) === 0xe0) return "audio/mpeg";
  if (eq([0x4f, 0x67, 0x67, 0x53])) return "audio/ogg";
  if (eq([0x52, 0x49, 0x46, 0x46]) && head(12).includes("WAVE")) return "audio/wav";
  if (eq([0x25, 0x50, 0x44, 0x46])) return "application/pdf";
  return null;
}

const uploadsDir = () => path.resolve(__dirname, "../../../uploads");

/** Direktori penyimpanan berkas (dipakai pembersihan saat pembayaran dibatalkan). */
export const getUploadsDir = () => uploadsDir();

export interface SavedUpload {
  id: number;
  url: string;
  mimeType: string;
  sizeBytes: number;
}

export const saveUpload = async (
  ownerUserId: number | null,
  input: z.infer<typeof uploadBodySchema>
): Promise<SavedUpload> => {
  const kind = input.kind as UploadKind;
  const allowed = KIND_MIMES[kind];

  if (!allowed.includes(input.mimeType)) {
    throw new UploadValidationError(
      "MIME_NOT_ALLOWED",
      `Tipe ${input.mimeType} tidak diizinkan untuk ${kind}.`
    );
  }

  const base64 = input.data.includes(",")
    ? (input.data.split(",").pop() as string)
    : input.data;

  let buffer: Buffer;
  try {
    buffer = Buffer.from(base64, "base64");
  } catch {
    throw new UploadValidationError("INVALID_BASE64", "Data berkas bukan base64 valid.");
  }

  if (buffer.length === 0) {
    throw new UploadValidationError("EMPTY_FILE", "Berkas kosong.");
  }

  if (buffer.length > KIND_MAX_BYTES[kind]) {
    throw new UploadValidationError(
      "FILE_TOO_LARGE",
      `Ukuran melebihi batas ${Math.round(KIND_MAX_BYTES[kind] / 1024 / 1024)} MB untuk ${kind}.`
    );
  }

  // Magic bytes harus cocok dengan klaim dan daftar izin jenis ini.
  const detected = detectMime(buffer);
  if (!detected || !allowed.includes(detected)) {
    throw new UploadValidationError(
      "MIME_MISMATCH",
      "Isi berkas tidak cocok dengan tipe yang dinyatakan."
    );
  }

  // Optimasi terpusat (hanya jenis gambar; PDF/audio lewat apa adanya).
  // Best-effort: berkas lolos magic-bytes tetapi gagal di-decode (rusak/
  // terpotong/eksotis) disimpan APA ADANYA agar kompatibel dengan perilaku
  // lama — yang ditolak hanya yang gagal VALIDASI (magic/dimensi).
  // Gagal di sini = belum ada file tertulis (tanpa yatim).
  let optimized: Awaited<ReturnType<typeof optimizeImage>> | null = null;
  if (isImageKind(kind)) {
    try {
      optimized = await optimizeImage(buffer, kind, detected);
    } catch (e) {
      if (
        !(e instanceof UploadValidationError) ||
        e.code !== "IMAGE_PROCESS_FAILED"
      ) {
        throw e;
      }
      optimized = null; // fallback: simpan asli
    }
  }
  const outBuffer = optimized?.buffer ?? buffer;
  const outMime = optimized?.mimeType ?? detected;
  const ext = outMime === "image/webp" ? ".webp" : (MIME_EXT[detected] ?? ".bin");
  const storageKey = `${randomUUID()}${ext}`;
  const dir = uploadsDir();
  await fs.mkdir(dir, { recursive: true });
  await fs.writeFile(path.join(dir, storageKey), outBuffer);

  const sha256 = createHash("sha256").update(outBuffer).digest("hex");

  const inserted = await db.insert(files).values({
    ownerUserId,
    kind,
    originalName: input.filename.slice(0, 255),
    mimeType: outMime,
    sizeBytes: outBuffer.length,
    width: optimized?.width ?? null,
    height: optimized?.height ?? null,
    originalSizeBytes:
      optimized && !optimized.skipped && outBuffer.length !== buffer.length
        ? buffer.length
        : null,
    storageKey,
    url: `/api/v1/files/{id}/content`,
    sha256,
  });

  // Ambil id via storageKey unik (drizzle 0.29 tanpa returning id).
  const rows = await db
    .select({ id: files.id })
    .from(files)
    .where(eq(files.storageKey, storageKey))
    .limit(1);

  if (!rows[0] || typeof inserted === "undefined") {
    // Catat gagal sebelum hapus agar tak ada byte yatim tanpa metadata.
    await fs.unlink(path.join(dir, storageKey)).catch(() => {});
    throw new Error("Gagal mencatat metadata berkas");
  }

  const id = rows[0].id;

  // Varian responsif (srcset): hanya lebar di bawah lebar asli, best-effort.
  // Gagal satu varian tidak menggagalkan unggahan utama.
  if (optimized && !optimized.skipped && optimized.width > 0) {
    const variants = await buildResponsiveVariants(outBuffer, kind, optimized.width);
    for (const v of variants) {
      const vKey = `${randomUUID()}-w${v.width}.webp`;
      try {
        await fs.writeFile(path.join(dir, vKey), v.buffer);
        await db.insert(fileVariants).values({
          fileId: id,
          width: v.width,
          storageKey: vKey,
          sizeBytes: v.buffer.length,
        });
      } catch {
        await fs.unlink(path.join(dir, vKey)).catch(() => {});
      }
    }
  }

  const url = `/api/v1/files/${id}/content`;
  await db
    .update(files)
    .set({ url })
    .where(eq(files.id, id));

  await db.insert(auditLogs).values({
    actorUserId: ownerUserId,
    action: "upload.create",
    targetType: "file",
    targetIdInt: id,
    metadata: {
      fileId: id,
      kind,
      sizeBytes: outBuffer.length,
      ...(optimized
        ? {
            optimized: !optimized.skipped,
            originalSizeBytes: buffer.length,
            width: optimized.width,
            height: optimized.height,
          }
        : {}),
    },
  });

  return { id, url, mimeType: outMime, sizeBytes: outBuffer.length };
};

export interface ServedFile {
  path: string;
  mimeType: string;
  sizeBytes: number;
  isPublic: boolean;
  /** Kursus yang merujuk berkas ini sebagai cover (untuk cek status draft). */
  coverCourseIds: number[];
}

export const resolveFileForServe = async (
  id: number,
  width?: number
): Promise<ServedFile | null> => {
  const rows = await db
    .select()
    .from(files)
    .where(eq(files.id, id))
    .limit(1);

  const row = rows[0];
  if (!row) return null;

  const fullPath = path.resolve(uploadsDir(), row.storageKey);
  if (!fullPath.startsWith(uploadsDir() + path.sep)) return null;

  try {
    await fs.access(fullPath);
  } catch {
    return null;
  }

  // Cover yang merujuk berkas ini (maks 10): dipakai untuk menolak akses
  // publik bila salah satunya masih draft (anti-bocor via enumerasi ID),
  // dan untuk mengizinkan pengelola kursus terkait (lihat controller).
  const coverRefs = await db
    .select({ id: courses.id, status: courses.status })
    .from(courses)
    .where(eq(courses.image, `/api/v1/files/${row.id}/content`))
    .limit(10);
  const draftOwned = coverRefs.some((c) => c.status === "draft");

  // Varian responsif (?w=): pilih varian terkecil yang >= lebar diminta.
  // Tanpa varian cocok (atau ?w tak valid) = berkas asli. Akses privat/publik
  // tetap mengikuti baris file induk — varian tak pernah membuka akses baru.
  let servePath = fullPath;
  let serveMime = row.mimeType;
  let serveSize = row.sizeBytes;
  if (
    typeof width === "number" &&
    Number.isInteger(width) &&
    width > 0 &&
    width <= 5000
  ) {
    const variants = await db
      .select()
      .from(fileVariants)
      .where(eq(fileVariants.fileId, id))
      .orderBy(asc(fileVariants.width));
    const fit = variants.find((v) => v.width >= width) ?? null;
    if (fit) {
      const variantPath = path.resolve(uploadsDir(), fit.storageKey);
      if (variantPath.startsWith(uploadsDir() + path.sep)) {
        try {
          await fs.access(variantPath);
          servePath = variantPath;
          serveMime = "image/webp";
          serveSize = fit.sizeBytes;
        } catch {
          // Varian hilang di disk — jatuh kembali ke berkas asli.
        }
      }
    }
  }

  return {
    path: servePath,
    mimeType: serveMime,
    sizeBytes: serveSize,
    // Hanya aset kursus + avatar/sampul/tanda tangan yang publik. Tugas +
    // berkas pelamar (owner NULL) hanya pemilik/admin (serveFile);
    // applicant_* selalu non-publik.
    isPublic:
      ["image", "audio", "pdf", "cover", "avatar", "profile_cover", "signature"].includes(row.kind) && !draftOwned,
    coverCourseIds: coverRefs.map((c) => c.id),
  };
};

export const getFileOwner = async (id: number) => {
  const rows = await db
    .select({ id: files.id, ownerUserId: files.ownerUserId, kind: files.kind })
    .from(files)
    .where(eq(files.id, id))
    .limit(1);
  return rows[0] ?? null;
};

/** Hapus metadata + byte berkas (best-effort). Dipakai saat kursus dihapus.
 * Varian responsif ikut dihapus dari disk (baris DB ter-cascade FK).
 * Tidak melempar bila berkas sudah hilang — penghapusan kursus tetap sukses. */
export const deleteFileById = async (id: number, actorId: number | null = null): Promise<boolean> => {
  const rows = await db.select().from(files).where(eq(files.id, id)).limit(1);
  const row = rows[0];
  if (!row) return false;
  const variants = await db
    .select({ storageKey: fileVariants.storageKey })
    .from(fileVariants)
    .where(eq(fileVariants.fileId, id));
  await db.delete(files).where(eq(files.id, id));
  const wipe = async (key: string): Promise<void> => {
    try {
      const fullPath = path.resolve(uploadsDir(), key);
      if (fullPath.startsWith(uploadsDir() + path.sep)) {
        await fs.unlink(fullPath);
      }
    } catch {
      /* byte hilang — metadata sudah terhapus, abaikan */
    }
  };
  await wipe(row.storageKey);
  for (const v of variants) await wipe(v.storageKey);
  await db.insert(auditLogs).values({
    actorUserId: actorId,
    action: "upload.delete",
    targetType: "file",
    targetIdInt: id,
    metadata: { fileId: id, kind: row.kind },
  });
  return true;
};
