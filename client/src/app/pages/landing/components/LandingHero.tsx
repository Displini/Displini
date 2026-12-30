/** Full-screen photo with a curved lower edge and the tagline in the empty sky above the person. */
export function LandingHero() {
  return (
    <section
      data-section="hero"
      className="relative h-[100svh] min-h-[760px] md:min-h-[600px] overflow-hidden text-white"
    >
      <div className="absolute inset-0 bg-gray-900 [clip-path:ellipse(150%_100%_at_50%_0%)] lg:[clip-path:ellipse(120%_100%_at_50%_0%)]">
        <picture>
          <source media="(max-aspect-ratio: 3/4)" srcSet="/images/hero-walk-portrait.webp" width="710" height="941" />
          <img
            src="/images/hero-walk.webp"
            alt="Someone walking towards a city at sunrise, checking their watch"
            width="1672"
            height="941"
            {...{ fetchpriority: "high" }}
            className="absolute inset-0 h-full w-full object-cover object-[47%_60%]"
          />
        </picture>
        {/* Darkens only the sky, so the text on it stays readable. */}
        <div
          aria-hidden="true"
          className="absolute inset-0 bg-gradient-to-b from-gray-950/30 from-10% via-gray-950/30 via-45% to-transparent to-65%"
        />
      </div>

      <div className="relative mx-auto flex h-full max-w-6xl flex-col px-6 pb-14 pt-24 md:pb-24 md:pt-[max(7rem,16svh)]">
        <h1 className="text-4xl font-medium leading-tight tracking-tight md:text-6xl lg:text-7xl lg:leading-none">
          Stay focused.
          <br />
          Stay Displini.
        </h1>
        <p className="mt-4 max-w-[26ch] text-base font-medium leading-relaxed md:mt-6 md:max-w-none md:text-xl">
          Your tasks, appointments and health on one timeline.
        </p>
        <a
          href="/app/todo"
          className="mt-6 inline-flex min-h-12 items-center self-start rounded-full bg-white px-6 font-semibold text-gray-900 transition-colors hover:bg-gray-200 active:bg-gray-300 motion-reduce:transition-none focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-white md:mt-8"
        >
          Open the web planner
        </a>
        <p className="mt-auto text-sm md:text-base">The iPhone app is in development.</p>
      </div>
    </section>
  );
}
