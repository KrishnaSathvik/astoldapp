import Image from 'next/image';
import Link from 'next/link';
import { PROMISE, UTILITY_NAV } from '@/lib/site';
import styles from './SiteFooter.module.css';

/**
 * The mark, the promise, and the legal links. Features, iPhone, and Mac stay
 * in the header. No button here.
 */
export function SiteFooter() {
  return (
    <footer className={styles.footer}>
      <div className={`wrap ${styles.inner}`}>
        <div>
          <Link className={styles.brand} href="/">
            <Image src="/assets/mark-160.webp" alt="" width={22} height={22} />
            As Told
          </Link>
          <p className={styles.promise}>
            {PROMISE}
            <span className={styles.copyright}>© 2026 As Told</span>
          </p>
        </div>

        <nav className={styles.links} aria-label="Legal and support">
          {UTILITY_NAV.map(({ href, label }) => (
            <Link key={href} href={href}>
              {label}
            </Link>
          ))}
        </nav>
      </div>
    </footer>
  );
}
