import { StoreBadge } from '@/components/AppStoreButton';
import { MacShot } from '@/components/MacShot';
import { ProductSplit } from '@/components/ProductSplit';
import { Section } from '@/components/Section';
import { pageMetadata, versioned } from '@/lib/site';
import styles from './page.module.css';

export const metadata = pageMetadata({
  title: 'As Told for Mac',
  description:
    'As Told on Mac: folders in the sidebar, the note beside them, and Calendar and Search when you need a note again.',
  path: '/mac',
  image: versioned('/og-mac.png'),
});

export default function MacPage() {
  return (
    <>
      <section className={styles.meet}>
        <div className="wrap">
          <div className={styles.meetCopy}>
            <span className="eyebrow">Mac</span>
            <h1>As Told on Mac.</h1>
            <p className="lede">Folders on the left. The note in the rest of the window.</p>
            <div className={styles.cta}>
              <StoreBadge platform="mac" />
            </div>
          </div>
          <div className={styles.heroWindow}>
            <MacShot
              size="xl"
              priority
              src="/assets/shots/mac-library-light.webp"
              alt="As Told on Mac. The sidebar lists Ideas, Learning, Personal, and Work, which is selected, then standalone notes, Search, Calendar, and Settings. Quarterly planning is open on the right."
            />
          </div>
        </div>
      </section>

      <Section id="write" tone="warm">
        <ProductSplit
          mediaLed
          eyebrow="Write"
          title="Write and organize."
          lede="Open a folder and the writing takes the rest of the window. Headings, lists, and a checklist, with the toolbar above the words."
          media={
            <MacShot
              size="lg"
              src="/assets/shots/mac-note-light.webp"
              alt="Yellowstone notes on Mac, in the Learning folder. A heading, a packing list, a checklist, a numbered route, and a Swift code card."
            />
          }
        >
          <p className={styles.para}>
            The microphone sits beside Notes in the sidebar. A transcript becomes a note, the same way it does on iPhone.
          </p>
        </ProductSplit>
      </Section>

      <Section id="find">
        <ProductSplit
          reverse
          eyebrow="Return"
          title="Find it again."
          lede="Search and Calendar sit at the bottom of the sidebar. Pick a day and that day’s notes are listed under the month, with the folder each one belongs to."
          media={
            <MacShot
              size="lg"
              src="/assets/shots/mac-calendar-light.webp"
              alt="The As Told calendar on Mac for November 2026. The 25th is selected. Quarterly planning, Yellowstone notes, and Quick thoughts are listed under the month."
            />
          }
        />
      </Section>
    </>
  );
}
