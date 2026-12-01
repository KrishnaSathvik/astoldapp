import Link from 'next/link';
import { FinalCTA } from '@/components/FinalCTA';
import { PageHero } from '@/components/PageHero';
import { PhoneShot } from '@/components/PhoneShot';
import { Section, SectionIntro } from '@/components/Section';
import { pageMetadata } from '@/lib/site';
import styles from './page.module.css';

export const metadata = pageMetadata({
  title: 'Multilingual Voice Notes',
  description:
    'Speak naturally across languages without choosing one first. As Told is designed for multilingual voice notes and natural code-switching, with no forced translation.',
  path: '/languages',
});

/**
 * A search landing page, and nothing more.
 *
 * It used to open with five chips — Telugu · Hindi · Telugu + English · Hindi +
 * English · English — over a tabbed switcher of Telugu and Hindi specimens, then
 * a Hindi closing example. Every one of those is real, and together they told a
 * visitor that As Told is a three-language app. They are the groups whose quality
 * is *measured* before a release, which is release evidence, not a product
 * boundary (`RULES.md` §7, "Language claims"), and they are now named in exactly
 * one place: the Support answer for "Which languages can I speak?".
 *
 * Cut on 2026-08-29 from four sections and a device to two and none. The device
 * it carried was a note in a particular script — the exact visual this page was
 * rebuilt to stop showing. It has one device again since 2026-09-01, and it is
 * the **recording screen**: a timer, the word Listening, a level meter, and no
 * language control anywhere on it. That is the page's whole claim as a picture,
 * and it cannot be read as a list of which languages are allowed.
 *
 * `/multilingual` still 308s here (`next.config.ts`), and the route stays in the
 * sitemap — but it is out of the primary navigation and out of the footer.
 * Neither Home nor Features links to it, because how voice treats languages is
 * a property of voice, not a destination (`RULES.md` §7, "Language claims").
 */
export default function LanguagesPage() {
  return (
    <>
      <PageHero
        align="center"
        eyebrow="Multilingual voice notes"
        title="Multilingual voice notes, without the language picker."
        lede="Start speaking first. As Told is built for voice notes that don't always stay in one language — there is nothing to choose before you record, and nothing you said is translated into a different language afterwards."
      >
        <div className={`reveal ${styles.heroShot}`}>
          <PhoneShot
            size="xl"
            priority
            src="/assets/shots/quickvoice-light.webp"
            alt="As Told recording: Cancel at the top, an elapsed time of 00:21, the word Listening, a live level meter, and Pause beside a round stop button. Nothing on the screen asks which language is being spoken."
          />
        </div>
      </PageHero>

      <Section flush>
        <div className={`reveal ${styles.principles}`}>
          <span>No language picker</span>
          <span>Switch naturally</span>
          <span>No forced translation</span>
        </div>
      </Section>

      <Section tone="warm">
        <SectionIntro
          title="Accuracy isn't identical everywhere."
          lede="Speech recognition varies. How well it does depends on the language, the accent, the room, the microphone, and how much the languages are mixed — so it is worth saying plainly that this is a capability, not a guarantee. Multilingual and mixed-language voice is tested before every release, and what comes back is your words in the language you used: punctuated and broken into paragraphs, never rewritten and never translated."
          wide
        >
          <p className={styles.note}>
            <Link className="textlink" href="/features#voice">
              See features →
            </Link>
          </p>
        </SectionIntro>
      </Section>

      <FinalCTA title="Say it however it comes." />
    </>
  );
}
