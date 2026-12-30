const BODY = "border-[0.25cqw] border-gray-600 bg-black";
const BAND = "mx-auto w-[10cqw] bg-gray-700 dark:bg-gray-600";

function Screen({ name, width, height, className }: { name: string; width: number; height: number; className: string }) {
  return (
    <img
      src={`/images/screens/${name}.webp`}
      alt=""
      width={width}
      height={height}
      loading="lazy"
      className={`h-auto w-full ${className}`}
    />
  );
}

/** An Apple Watch, a MacBook and an iPhone that rise from behind the footer. Sizes are in cqw, so they keep their proportions. */
export function DevicePreviews() {
  return (
    <div
      role="img"
      aria-label="Displini on an Apple Watch, a MacBook and an iPhone"
      className="mx-[-16%] mt-12 [container-type:inline-size] sm:mx-0 md:mt-16"
    >
      <div aria-hidden="true" className="relative h-[42cqw] overflow-hidden">
        <div className={`absolute left-[14cqw] top-0 w-[72cqw] rounded-t-[2cqw] p-[0.9cqw] ${BODY}`}>
          <Screen name="mac" width={1920} height={1200} className="rounded-t-[1cqw]" />
        </div>
        <div className="absolute left-[13cqw] top-[15cqw] w-[15cqw]">
          <div className={`h-[5cqw] rounded-t-[1.4cqw] ${BAND}`} />
          <div className={`relative -my-[0.6cqw] rounded-[4cqw] p-[0.8cqw] ${BODY}`}>
            <span className="absolute -right-[1cqw] top-[4.5cqw] h-[3cqw] w-[0.8cqw] rounded-r-[0.5cqw] bg-gray-600" />
            <Screen name="watch" width={520} height={620} className="rounded-[3cqw]" />
          </div>
          <div className={`h-[14cqw] ${BAND}`} />
        </div>
        <div className={`absolute left-[66cqw] top-[7cqw] w-[20cqw] rounded-[3.2cqw] p-[0.6cqw] ${BODY}`}>
          <Screen name="iphone" width={804} height={1748} className="rounded-[2.5cqw]" />
        </div>
      </div>
    </div>
  );
}
