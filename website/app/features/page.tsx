import { Section, SectionIntro } from '@/components/Section';
import { pageMetadata } from '@/lib/site';
import styles from './page.module.css';

export const metadata = pageMetadata({
  title: 'Features',
  description:
    'What As Told does: write, speak, organize in folders, search, return by day, optional iCloud sync, App Lock, and recovery. Notes stay on your devices.',
  path: '/features',
});

const FEATURES = [
  {
    id: 'write',
    title: 'Write naturally',
    body: 'Plain text with headings, lists, and checklists.',
  },
  {
    id: 'voice',
    title: 'Speak your thoughts',
    body: 'Record, pause, resume, and transcribe.',
  },
  {
    id: 'folders',
    title: 'Keep things together',
    body: 'Folders for organizing notes.',
  },
  {
    id: 'search',
    title: 'Find what matters',
    body: 'Search through your notes.',
  },
  {
    id: 'calendar',
    title: 'Find it by day',
    body: 'Return to notes using the calendar.',
  },
  {
    id: 'sync',
    title: 'Optional iCloud sync',
    body: 'Use your notes across supported devices when sync is enabled.',
  },
  {
    id: 'lock',
    title: 'App Lock',
    body: 'Protect access with supported device authentication.',
  },
  {
    id: 'recovery',
    title: 'Recovery when needed',
    body: 'Recover eligible deleted notes, failed saves, or interrupted recordings.',
  },
] as const;

/**
 * Capabilities, in type. No screenshots — Home and the platform pages already
 * show the product. The second half is the part a feature name cannot carry:
 * consent, where notes live, and what can be recovered.
 */
export default function FeaturesPage() {
  return (
    <>
      <section className={styles.hero}>
        <div className="wrap">
          <span className="eyebrow">Features</span>
          <h1>The little things that make it yours.</h1>
          <p className="lede">
            Everything you need to capture, shape, organize, and return to your words.
          </p>
        </div>
      </section>

      <Section width="shell" flush>
        <ol className={styles.index}>
          {FEATURES.map((feature, index) => (
            <li key={feature.id} id={feature.id}>
              <span className={styles.marker}>{String(index + 1).padStart(2, '0')}</span>
              <h2>{feature.title}</h2>
              <p>{feature.body}</p>
            </li>
          ))}
        </ol>
      </Section>

      <Section id="keeping" tone="warm" width="shell">
        <SectionIntro
          eyebrow="In practice"
          title="Where your words stay."
          lede="A short account of recording, storage, and recovery."
        />
        <div className={styles.keeping}>
          <article>
            <h3>Before a recording is sent</h3>
            <p>
              Recording stays on your iPhone. The first time you transcribe, As Told asks. The audio goes to OpenAI and is not kept. Nothing else from the note is sent — no title, no existing text, no search history.
            </p>
            <p>
              There is no language to choose before you speak, and speech is not translated into another language. Punctuation, capitalization, and paragraph breaks are added so it reads as writing. The words themselves stay.
            </p>
          </article>
          <article>
            <h3>On your devices</h3>
            <p>
              No As Told account. The library is stored on your iPhone and, if you use it, on your Mac. Folders, search, and the calendar work without a connection.
            </p>
            <p>
              iCloud sync stays off until you turn it on in Settings. It uses the Apple Account already on the device. Turning sync off keeps every note on the device. App Lock is off until you turn it on: Face ID or Touch ID on iPhone, from Profile, and the Mac’s own authentication, from Settings. Appearance is Light, Dark, or the device’s own setting.
            </p>
          </article>
          <article>
            <h3>When something goes wrong</h3>
            <p>
              Delete a note and Undo brings it back at once. After that it stays in Recently Deleted for 30 days — in Profile on iPhone, in Settings on Mac — where you can restore it.
            </p>
            <p>
              If a save fails and As Told closes, those words can be offered back next launch as a new note. If transcription fails, the recording stays on your iPhone so you can retry or delete it. It is removed within 24 hours either way, and nothing is uploaded while it waits.
            </p>
          </article>
        </div>
      </Section>
    </>
  );
}
