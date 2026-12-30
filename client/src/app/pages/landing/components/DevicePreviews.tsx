const BODY = "border-[0.25cqw] border-gray-600 bg-black";
const DISPLAY = "bg-gray-900 dark:bg-gray-950";
const BAND = "mx-auto w-[10cqw] bg-gray-700 dark:bg-gray-600";

/** An Apple Watch, a MacBook and an iPhone with empty displays, rising from behind the footer. Sizes are in cqw, so they keep their proportions. */
export function DevicePreviews() {
  return (
    <div aria-hidden="true" className="mx-[-16%] mt-12 [container-type:inline-size] sm:mx-0 md:mt-16">
      <div className="relative h-[42cqw] overflow-hidden">
        <div className={`absolute left-[14cqw] top-0 w-[72cqw] rounded-t-[2cqw] p-[0.9cqw] ${BODY}`}>
          <div className={`h-[44cqw] rounded-t-[1cqw] ${DISPLAY}`} />
        </div>
        <div className="absolute left-[13cqw] top-[15cqw] w-[15cqw]">
          <div className={`h-[5cqw] rounded-t-[1.4cqw] ${BAND}`} />
          <div className={`relative -my-[0.6cqw] rounded-[4cqw] p-[0.8cqw] ${BODY}`}>
            <span className="absolute -right-[1cqw] top-[4.5cqw] h-[3cqw] w-[0.8cqw] rounded-r-[0.5cqw] bg-gray-600" />
            <div className={`h-[15.4cqw] rounded-[3cqw] ${DISPLAY}`} />
          </div>
          <div className={`h-[14cqw] ${BAND}`} />
        </div>
        <div className={`absolute left-[66cqw] top-[7cqw] w-[20cqw] rounded-[3.2cqw] p-[0.6cqw] ${BODY}`}>
          <div className={`relative h-[40cqw] rounded-[2.5cqw] ${DISPLAY}`}>
            <span className="absolute left-1/2 top-[0.8cqw] h-[1.6cqw] w-[5.5cqw] -translate-x-1/2 rounded-full bg-black" />
          </div>
        </div>
      </div>
    </div>
  );
}
