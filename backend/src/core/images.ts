export const MAX_IMAGE_BYTES = 5 * 1024 * 1024;

export const IMAGE_EXTENSIONS: Record<string, string> = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
};

export const IMAGE_CONTENT_TYPES: Record<string, string> = {
  jpg: 'image/jpeg',
  png: 'image/png',
  webp: 'image/webp',
};

/** uploads/<uuid>.<ext> */
export const IMAGE_KEY_RE = /^uploads\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|webp)$/;

export function contentTypeOfKey(key: string): string | null {
  const m = IMAGE_KEY_RE.exec(key);
  return m ? (IMAGE_CONTENT_TYPES[m[1] as string] ?? null) : null;
}

/** imageUrl = ASSET_BASE_URL + "/" + imageKey。ベースが空ならローカル配信URLをオリジンから組み立てる。 */
export function buildImageUrl(assetBaseUrl: string, key: string, origin?: string): string | null {
  const base = assetBaseUrl || (origin ? `${origin}/_local/files` : '');
  return base ? `${base}/${key}` : null;
}
