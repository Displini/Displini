import { PRIVACY_FACTS } from "../constants";

/** What happens with someone's data today, and their rights under European law. */
export function LandingPrivacy() {
  return (
    <section id="privacy" data-section="privacy" className="mx-auto max-w-6xl px-6 py-16 md:py-24">
      <div className="grid gap-8 lg:grid-cols-12 lg:gap-16">
        <div className="lg:col-span-4">
          <h2 className="text-3xl font-medium leading-tight tracking-tight [text-wrap:balance] md:text-4xl">
            Your data and your privacy
          </h2>
          <p className="mt-4 max-w-prose leading-relaxed text-gray-600 dark:text-gray-300">
            Displini is made in the Netherlands, so European privacy rules apply. This is what happens with your data
            today.
          </p>
        </div>
        <dl className="border-b border-gray-200 dark:border-gray-700 lg:col-span-8">
          {PRIVACY_FACTS.map((fact) => (
            <div
              key={fact.title}
              className="border-t border-gray-200 py-5 dark:border-gray-700 md:grid md:grid-cols-8 md:gap-4"
            >
              <dt className="font-semibold md:col-span-2">{fact.title}</dt>
              <dd className="mt-1 max-w-prose leading-relaxed text-gray-600 dark:text-gray-300 md:col-span-6 md:mt-0">
                {fact.text}
              </dd>
            </div>
          ))}
        </dl>
      </div>
    </section>
  );
}
