import { Request, Response } from "express";

/**
 * Header cache katalog publik.
 *
 * Hanya respons yang memang boleh dibagikan (anonim + data published/aktif)
 * yang mendapat `Cache-Control: public`. Respons bertoken (termasuk admin)
 * selalu `private, no-store` agar draft/data per-akun tidak pernah masuk
 * shared cache. ETag digenerate otomatis oleh Express untuk `res.json`.
 */
export const setCatalogCacheHeaders = (
  req: Request,
  res: Response,
  cacheable: boolean,
  maxAge = 60,
  staleWhileRevalidate = 60
): void => {
  const hasAuthorization = Boolean(req.headers.authorization);
  if (cacheable && !hasAuthorization) {
    res.set(
      "Cache-Control",
      `public, max-age=${maxAge}, stale-while-revalidate=${staleWhileRevalidate}`
    );
  } else {
    res.set("Cache-Control", "private, no-store");
    res.set("Vary", "Authorization");
  }
};
