import type { ReactNode } from 'react';
import { AppStoreButton } from './AppStoreButton';
import { MacShot } from './MacShot';
import { PhoneShot } from './PhoneShot';
import styles from './Hero.module.css';

type Shot = { src: string; alt: string };

type Props = {
  eyebrow?: string;
  title: ReactNode;
  lede: ReactNode;
  shot: Shot;
  mac: Shot;
};

export function Hero({ eyebrow, title, lede, shot, mac }: Props) {
  return (
    <section className={styles.hero}>
      <div className={`wrap ${styles.grid}`}>
        <div className={styles.copy}>
          {eyebrow ? <span className="eyebrow">{eyebrow}</span> : null}
          <h1>{title}</h1>
          <p className={`lede ${styles.lede}`}>{lede}</p>
          <div className={styles.cta}>
            <AppStoreButton />
          </div>
          <ul className={styles.proof} aria-label="As Told at a glance">
            <li>iPhone and Mac</li>
            <li>No account</li>
            <li>On your devices</li>
          </ul>
        </div>

        <div className={styles.stage}>
          <figure className={styles.device}>
            <MacShot src={mac.src} alt={mac.alt} size="lg" priority />
            <figcaption>Mac</figcaption>
          </figure>
          <figure className={styles.device}>
            <PhoneShot src={shot.src} alt={shot.alt} size="md" priority />
            <figcaption>iPhone</figcaption>
          </figure>
        </div>
      </div>

      <nav className={`wrap ${styles.verbs}`} aria-label="On this page">
        <a href="#write">Write it.</a>
        <a href="#say">Say it.</a>
        <a href="#find">Find it.</a>
      </nav>
    </section>
  );
}
