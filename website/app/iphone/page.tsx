import { StoreBadge } from '@/components/AppStoreButton';
import { PhoneShot } from '@/components/PhoneShot';
import { ProductSplit } from '@/components/ProductSplit';
import { Section } from '@/components/Section';
import { pageMetadata, versioned } from '@/lib/site';
import styles from './page.module.css';

export const metadata = pageMetadata({
  title: 'As Told for iPhone',
  description:
    'As Told on iPhone: the library, a note you can shape, and a calendar for the day you wrote it. Search and folders sit with them.',
  path: '/iphone',
  image: versioned('/og-iphone.png'),
});

export default function IphonePage() {
  return (
    <>
      <section className={styles.meet}>
        <div className={`wrap ${styles.meetGrid}`}>
          <div className={styles.meetCopy}>
            <span className="eyebrow">iPhone</span>
            <h1>As Told on iPhone.</h1>
            <p className="lede">
              A place to capture a thought wherever you are. Open the library, write, or say it, and leave.
            </p>
            <div className={styles.cta}>
              <StoreBadge platform="iphone" />
            </div>
          </div>
          <PhoneShot
            size="lg"
            priority
            src="/assets/shots/home-light.webp"
            alt="The As Told library on iPhone. Profile, Calendar, New Folder, New Note, and the microphone are across the top. Notes are listed below, and Search notes is at the bottom."
          />
        </div>
      </section>

      <Section id="write">
        <ProductSplit
          reverse
          mediaLed
          eyebrow="Writing"
          title="A comfortable place to write."
          lede="The note is the page. A heading, a list, a checklist — or none of those. The toolbar sits with the keyboard, and only while you are writing."
          media={
            <PhoneShot
              size="lg"
              src="/assets/shots/toolbar-light.webp"
              alt="Japan Trip on iPhone with the keyboard open. The heading Before we book, a short paragraph, and a checklist, with the writing toolbar — text style, lists, checklist, and the microphone — just above the keys."
            />
          }
        >
          <p className={styles.para}>
            The microphone is in the library header, and again at the end of the toolbar inside a note. What you say comes back as ordinary writing.
          </p>
        </ProductSplit>
      </Section>

      <Section id="find" tone="warm">
        <ProductSplit
          eyebrow="Return"
          title="Find it, and come back."
          lede="Search sits at the bottom of the library, for a word you remember. The calendar is in the header, for the day. A dot marks a day that has notes."
          media={
            <PhoneShot
              size="lg"
              src="/assets/shots/calendar-light.webp"
              alt="The As Told calendar on iPhone for August 2026. Days with notes carry dots, the 31st is selected, and that day’s notes are listed under the month."
            />
          }
        >
          <p className={styles.para}>
            Folders, when you make them, live at the top of the library. Notes that are not in one stay listed on their own.
          </p>
        </ProductSplit>
      </Section>
    </>
  );
}
