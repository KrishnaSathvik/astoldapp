import type { Metadata } from 'next';

/**
 * `www` on purpose, and it must match the Vercel project's **primary** domain.
 *
 * Both hosts are attached; `www` is primary, so the bare apex 308-redirects to
 * it. Every absolute URL the site emits is built from this one constant —
 * canonical, `og:url`, `og:image`, sitemap — so when it named the apex, every
 * page was declaring a canonical that immediately redirected somewhere else.
 * If the primary is ever changed in Vercel, change it here in the same breath.
 */
export const SITE_URL = 'https://www.astold.app';

export const SITE_NAME = 'As Told';
export const TAGLINE = 'Write it. Say it. Keep it.';
export const PROMISE = 'Anything you want to put into words.';

/**
 * The product, and nothing else.
 *
 * The wordmark is Home. Features explains what As Told does, without screenshots.
 * iPhone and Mac are the two native apps, so each one can show its own window.
 * Voice is a capability of the product, not a fourth destination — it lives on
 * `/features`, and `/voice` redirects there. Privacy, Support, and Terms stay in
 * the footer.
 *
 * `Multilingual` is how voice behaves, not a pillar (`RULES.md` §7, "Language
 * claims"). `/languages` stays a reachable page. It is not in this list.
 */
export const PRIMARY_NAV = [
  { href: '/features', label: 'Features' },
  { href: '/iphone', label: 'iPhone' },
  { href: '/mac', label: 'Mac' },
] as const;

/**
 * Legal and support, and the only place they appear. The header used to carry
 * Privacy and Support as well; a link that exists twice on every page is not
 * twice as findable, it just makes the header look like a table of contents.
 */
export const UTILITY_NAV = [
  { href: '/privacy', label: 'Privacy' },
  { href: '/support', label: 'Support' },
  { href: '/terms', label: 'Terms' },
] as const;

/**
 * As Told shipped on 2026-08-26. This is the only place the store is named:
 * every CTA reads `APP_STORE_URL`, and the iOS Safari smart banner in
 * `app/layout.tsx` is built from `APP_STORE_ID`.
 *
 * Not nullable. It was, while there was nothing to link to, and the CTA carried
 * a matching "Coming to the App Store" state — both are gone. An app that is on
 * the store does not need a way to say it isn't.
 */
export const APP_STORE_ID = '6804007726';
export const APP_STORE_URL = `https://apps.apple.com/us/app/as-told/id${APP_STORE_ID}`;

/**
 * The Mac App Store listing, when one exists. There isn't one yet — a lookup
 * for this Apple ID returns iPhone and iPad only — so the Mac button uses the
 * same listing until this is a real Mac URL.
 */
export const MAC_APP_STORE_URL = APP_STORE_URL;

/**
 * The public mailbox on astold.app. Support, Privacy, and Terms read this one
 * constant. A bare address, no `mailto:`. It is not shown in the footer.
 */
export const SUPPORT_EMAIL: string | null = 'support@astold.app';

/**
 * Bump this whenever a social card or an icon in `public/` is redrawn.
 *
 * Link previews (iMessage, WhatsApp, Slack, X, LinkedIn, Facebook) and Google's
 * favicon cache key on the image URL, not on its bytes. The 2026-12-01 rebrand
 * replaced `og.png` and every icon in place, and shared links kept showing the
 * feather for weeks because the URLs had not changed. A new query string is a
 * new URL to every one of those caches, and the file keeps its name, so the
 * render scripts do not change.
 */
export const ASSET_VERSION = '2';

/** A `public/` path with the asset version appended, e.g. `/og.png?v=2`. */
export function versioned(path: string): string {
  return `${path}?v=${ASSET_VERSION}`;
}

/** The default social card. Pages without their own image use this one. */
export const OG_IMAGE = versioned('/og.png');

type PageMetaInput = {
  title: string;
  description: string;
  path: string;
  /** Social card, already versioned (see `versioned`). Defaults to `OG_IMAGE`. */
  image?: string;
};

export function pageMetadata({ title, description, path, image = OG_IMAGE }: PageMetaInput): Metadata {
  const url = `${SITE_URL}${path === '/' ? '/' : path}`;
  const imageUrl = `${SITE_URL}${image}`;
  return {
    title,
    description,
    alternates: { canonical: url },
    openGraph: {
      type: 'website',
      siteName: SITE_NAME,
      url,
      title,
      description,
      images: [
        {
          url: imageUrl,
          width: 1200,
          height: 630,
          alt: `${SITE_NAME} — ${PROMISE} ${TAGLINE}`,
        },
      ],
    },
    twitter: {
      card: 'summary_large_image',
      title,
      description,
      images: [imageUrl],
    },
  };
}
