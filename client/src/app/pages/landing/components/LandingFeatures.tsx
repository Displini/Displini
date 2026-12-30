import { PLANNER_PARTS } from "../constants";
import { DayPreview } from "./DayPreview";

/** What the four parts of the planner do, next to an example day. */
export function LandingFeatures() {
  return (
    <section id="features" data-section="features" className="mx-auto max-w-6xl px-6 py-16 md:py-24">
      <div className="grid gap-12 lg:grid-cols-12 lg:gap-16">
        <div className="lg:col-span-6">
          <h2 className="max-w-[18ch] text-3xl font-medium leading-tight tracking-tight [text-wrap:balance] md:text-4xl">
            See your whole day in one place
          </h2>
          <dl className="mt-8">
            {PLANNER_PARTS.map((part) => (
              <div
                key={part.title}
                className="border-t border-gray-200 py-5 dark:border-gray-700 sm:grid sm:grid-cols-[8rem_1fr] sm:gap-4"
              >
                <dt className="font-semibold">{part.title}</dt>
                <dd className="mt-1 leading-relaxed text-gray-600 dark:text-gray-300 sm:mt-0">{part.description}</dd>
              </div>
            ))}
          </dl>
        </div>
        <div className="lg:col-span-6">
          <DayPreview />
        </div>
      </div>
    </section>
  );
}
