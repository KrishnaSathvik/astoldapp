import { APP_STORE_URL, PROMISE, SITE_NAME, SITE_URL, versioned } from '@/lib/site';

/**
 * Structured data for search engines: the site, and the app it is about.
 *
 * No `offers` or `aggregateRating`. Both would be claims about the store
 * listing that this file cannot keep true on its own, and a stale price or
 * rating in structured data is worse than none.
 */
const data = {
  '@context': 'https://schema.org',
  '@graph': [
    {
      '@type': 'WebSite',
      '@id': `${SITE_URL}/#website`,
      url: SITE_URL,
      name: SITE_NAME,
      description: PROMISE,
    },
    {
      '@type': 'SoftwareApplication',
      '@id': `${SITE_URL}/#app`,
      name: SITE_NAME,
      url: SITE_URL,
      description:
        'A private notes app for iPhone and Mac. Write a note or say it, with multilingual voice transcription, and keep it on your devices.',
      applicationCategory: 'ProductivityApplication',
      operatingSystem: 'iOS, macOS',
      image: `${SITE_URL}${versioned('/android-chrome-512x512.png')}`,
      installUrl: APP_STORE_URL,
      sameAs: [APP_STORE_URL],
    },
  ],
};

export function JsonLd() {
  return (
    <script
      type="application/ld+json"
      // JSON.stringify output contains no markup; `<` is escaped anyway so a
      // future string field can never close the script element.
      dangerouslySetInnerHTML={{ __html: JSON.stringify(data).replace(/</g, '\\u003c') }}
    />
  );
}
