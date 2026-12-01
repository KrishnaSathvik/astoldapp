import Image from 'next/image';
import { TAGLINE } from '@/lib/site';
import { StoreButtons } from './AppStoreButton';
import styles from './FinalCTA.module.css';

/**
 * The homepage's closing invitation. The header does not carry a button, and
 * the shorter platform pages do not repeat this close.
 */
export function FinalCTA({ title = "Whatever's on your mind." }: { title?: string }) {
  return (
    <section className={styles.final}>
      <div className={`wrap reveal ${styles.inner}`}>
        <Image
          className={styles.feather}
          src="/assets/mark-160.webp"
          alt=""
          width={64}
          height={64}
        />
        <h2>{title}</h2>
        <p className={styles.tagline}>{TAGLINE}</p>
        <StoreButtons />
      </div>
    </section>
  );
}
