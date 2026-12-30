import { TRACKERS } from "../constants";

/** The trackers, as a plain list. */
export function LandingTrackers() {
  return (
    <section data-section="trackers" className="border-y border-gray-200 bg-white dark:border-gray-700 dark:bg-gray-800">
      <div className="mx-auto grid max-w-6xl gap-8 px-6 py-16 md:py-24 lg:grid-cols-12 lg:gap-16">
        <div className="lg:col-span-4">
          <h2 className="text-3xl font-medium leading-tight tracking-tight [text-wrap:balance] md:text-4xl">Turn on what you want to track</h2>
          <p className="mt-4 max-w-prose leading-relaxed text-gray-600 dark:text-gray-300">
            Trackers show up between your tasks. Leave out the ones you don't need.
          </p>
        </div>
        <ul className="grid sm:grid-cols-2 sm:gap-x-8 lg:col-span-8">
          {TRACKERS.map(({ title, description, icon: Icon }) => (
            <li key={title} className="flex gap-4 border-t border-gray-200 py-4 dark:border-gray-700">
              <Icon className="mt-0.5 h-5 w-5 shrink-0" aria-hidden="true" />
              <div>
                <h3 className="font-semibold">{title}</h3>
                <p className="text-sm leading-relaxed text-gray-600 dark:text-gray-300">{description}</p>
              </div>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}
