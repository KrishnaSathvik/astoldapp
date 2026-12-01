import Image from 'next/image';
import styles from './MacShot.module.css';

/** Seeded Mac window, captured at 1180×760 points on a 2× display. */
const SHOT_WIDTH = 2360;
const SHOT_HEIGHT = 1520;

type Props = {
  src: string;
  alt: string;
  /** Rendered width of the window at the widest breakpoint. */
  size?: 'pair' | 'md' | 'lg' | 'xl';
  priority?: boolean;
};

/**
 * A Mac window, shown whole. Same rule as a phone shot: nothing crops, masks,
 * or fades the capture. The frame is only the window's own corners.
 */
export function MacShot({ src, alt, size = 'lg', priority = false }: Props) {
  return (
    <div className={`${styles.window} ${styles[size]}`}>
      <Image
        src={src}
        alt={alt}
        width={SHOT_WIDTH}
        height={SHOT_HEIGHT}
        priority={priority}
        sizes="(max-width: 820px) 92vw, 820px"
        className={styles.shot}
      />
    </div>
  );
}

type FigureProps = {
  src: string;
  alt: string;
  caption: string;
};

export function MacFigure({ src, alt, caption }: FigureProps) {
  return (
    <figure className={styles.figure}>
      <MacShot src={src} alt={alt} size="pair" />
      <figcaption>{caption}</figcaption>
    </figure>
  );
}
