import { DevicePreviews } from "./DevicePreviews";
import { AVAILABILITY } from "../constants";

/** Which version exists today, and what comes next. */
export function LandingAvailability() {
  return (
    <section data-section="availability" className="overflow-hidden border-t border-gray-200 dark:border-gray-700">
      <div className="mx-auto max-w-6xl px-6 pt-16 md:pt-24">
        <h2 className="text-3xl font-medium leading-tight tracking-tight md:text-4xl">Where you can use it</h2>
        <dl className="mt-8 border-b border-gray-200 dark:border-gray-700">
          {AVAILABILITY.map((item) => (
            <div
              key={item.device}
              className="border-t border-gray-200 py-5 dark:border-gray-700 md:grid md:grid-cols-12 md:gap-4"
            >
              <dt className="font-semibold md:col-span-4">{item.device}</dt>
              <dd className="md:col-span-3">{item.status}</dd>
              <dd className="mt-1 leading-relaxed text-gray-600 dark:text-gray-300 md:col-span-5 md:mt-0">
                {item.detail}
              </dd>
            </div>
          ))}
        </dl>
        <DevicePreviews />
      </div>
    </section>
  );
}
