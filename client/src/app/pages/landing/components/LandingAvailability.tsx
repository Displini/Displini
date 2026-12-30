import { DevicePreviews } from "./DevicePreviews";
import { AVAILABILITY, SOCIAL_LINKS } from "../constants";

const linkStyle =
  "inline-flex min-h-11 items-center font-semibold underline underline-offset-4 hover:no-underline active:opacity-70 focus-visible:outline focus-visible:outline-2 focus-visible:outline-gray-900 dark:focus-visible:outline-white";

/** Which version exists today, and where to hear about the rest. */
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
        <div className="mt-8 flex flex-wrap items-center gap-x-6">
          <p>Follow us to hear when the iPhone app is out:</p>
          <ul className="flex flex-wrap gap-x-6">
            {SOCIAL_LINKS.map((link) => (
              <li key={link.label}>
                <a href={link.href} target="_blank" rel="noopener noreferrer" className={linkStyle}>
                  {link.label}
                </a>
              </li>
            ))}
          </ul>
        </div>
        <DevicePreviews />
      </div>
    </section>
  );
}
