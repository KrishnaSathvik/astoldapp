import Link from 'next/link';
import { StoreButtons } from '@/components/AppStoreButton';
import { FinalCTA } from '@/components/FinalCTA';
import { MacShot } from '@/components/MacShot';
import { PhoneShot } from '@/components/PhoneShot';
import { Section, SectionIntro } from '@/components/Section';
import { pageMetadata } from '@/lib/site';
import styles from './page.module.css';

export const metadata = pageMetadata({
  title: 'As Told — Private Notes for iPhone and Mac',
  description:
    'Private notes for iPhone and Mac. Write it or say it with multilingual voice transcription, keep it on your devices, and find it again by folder, word, or day.',
  path: '/',
});

/**
 * The product story, once. Capabilities live on /features. The platform pages
 * show the iPhone and the Mac window. This page does not repeat either.
 */
export default function HomePage() {
  return (
    <>
      <section className={styles.hero}>
        <div className="wrap">
          <div className={styles.heroCopy}>
            <span className="eyebrow">iPhone and Mac</span>
            <h1>Anything you want to put into words.</h1>
            <p className="lede">
              Write it down, or say it out loud. Keep it somewhere that feels like yours.
            </p>
            <div className={styles.actions}>
              <StoreButtons />
            </div>
          </div>

          <div className={styles.stage}>
            <MacShot
              size="lg"
              priority
              src="/assets/shots/mac-library-light.webp"
              alt="As Told on Mac. The sidebar lists the folders Ideas, Learning, Personal, and Work, then notes that are not in a folder, Search, Calendar, and Settings. Quarterly planning is open beside the sidebar."
            />
            <PhoneShot
              size="companion"
              priority
              src="/assets/shots/structure-light.webp"
              alt="A note on iPhone called Japan Trip: a heading, a line of prose, a checklist, a numbered route, and a packing list."
            />
          </div>
        </div>
      </section>

      <Section id="begin">
        <SectionIntro
          eyebrow="Begin"
          title="Write it. Or say it."
          lede="Two ways into the same library. Neither one asks you to set anything up first."
        />
        <div className={styles.ways}>
          <article className={styles.way}>
            <PhoneShot
              size="md"
              src="/assets/shots/note-light.webp"
              alt="A note on iPhone called Weekend Plan. Two paragraphs about a Saturday trail and a Sunday left open. A microphone sits at the bottom of the screen."
            />
            <h3>Write</h3>
            <p>Open a note and start. Leave it as paragraphs, or give it a heading when the thought has a shape.</p>
          </article>
          <article className={styles.way}>
            <PhoneShot
              size="md"
              src="/assets/shots/quickvoice-light.webp"
              alt="As Told recording on iPhone. Cancel at the top, a timer at 00:21, the word Listening, a live level meter, and Pause beside a round stop button."
            />
            <h3>Say</h3>
            <p>
              Tap the microphone and talk. Pause if you need to. What comes back is an ordinary note, with nothing marking it as spoken.
            </p>
          </article>
        </div>
        <p className={styles.more}>
          <Link className="textlink" href="/features">
            See what else As Told does
          </Link>
        </p>
      </Section>

      <Section id="shape" tone="warm" width="shell">
        <SectionIntro
          eyebrow="Writing"
          title="Give your words some shape."
          lede="A heading, a list, a checklist — when you want them. The toolbar stays with the writing, not in the way of it."
        />
        <div className={`reveal ${styles.shape}`}>
          <MacShot
            size="xl"
            src="/assets/shots/mac-note-light.webp"
            alt="Yellowstone notes on Mac, in the Learning folder. A heading, a packing list, a checklist, a numbered route, and a Swift code card, with the writing toolbar above the words."
          />
        </div>
      </Section>

      <Section id="return" tight>
        <div className={styles.find}>
          <div>
            <span className="eyebrow">Return</span>
            <h2>There when you need it again.</h2>
            <p className={`lede ${styles.findLede}`}>
              A folder when you remember the topic. Search when you remember a word. The calendar when you remember the day.
            </p>
            <div className={styles.facts}>
              <div>
                <h3>Folder</h3>
                <p>What belongs together, in a flat list. Notes that are not in one stay on their own.</p>
              </div>
              <div>
                <h3>Search</h3>
                <p>On iPhone it sits at the bottom of the library. On Mac it sits at the bottom of the sidebar.</p>
              </div>
              <div>
                <h3>Calendar</h3>
                <p>A dot marks a day with notes. Open the day and the notes are listed under the month.</p>
              </div>
            </div>
          </div>
          <MacShot
            size="lg"
            src="/assets/shots/mac-calendar-light.webp"
            alt="The As Told calendar on Mac for November 2026. The 25th is selected. Quarterly planning, Yellowstone notes, and Quick thoughts are listed under the month, each with its folder."
          />
        </div>
      </Section>

      <Section id="platforms" tone="warm" tight>
        <SectionIntro
          eyebrow="iPhone and Mac"
          title="Your words, wherever you are."
          lede="The same kind of note on both. Folders, search, and the calendar on both."
        />
        <div className={styles.platforms}>
          <article className={styles.platform}>
            <h3>iPhone</h3>
            <p>The library in your hand. Write, or tap the microphone in the header. Search and the calendar are a tap away.</p>
            <Link className="textlink" href="/iphone">
              See iPhone
            </Link>
          </article>
          <article className={styles.platform}>
            <h3>Mac</h3>
            <p>Folders on the left, the note in the rest of the window. The microphone sits beside Notes. Calendar and Settings stay at the bottom.</p>
            <Link className="textlink" href="/mac">
              See Mac
            </Link>
          </article>
        </div>
        <p className={styles.sync}>
          iCloud sync is off until you turn it on in Settings. It uses the Apple Account already on the device — As Told never asks you to create one. Turning sync off keeps every note on the device.
        </p>
      </Section>

      <FinalCTA title="Your thoughts. Your words. As told." />
    </>
  );
}
