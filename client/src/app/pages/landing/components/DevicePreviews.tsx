const BODY = "border-[0.25cqw] border-gray-600 bg-black";
/** The same color as the page. */
const DISPLAY = "bg-gray-50 dark:bg-gray-900";
const BAND = "mx-auto w-[9.4cqw] bg-gray-700 dark:bg-gray-600";

/** An Apple Watch, a MacBook, an iPad and an iPhone with empty displays, rising from behind the footer. Sizes are in cqw, so they keep their proportions. */
export function DevicePreviews() {
  return (
    <div aria-hidden="true" className="mx-[-6%] mt-12 [container-type:inline-size] sm:mx-0 md:mt-16">
      <div className="relative h-[42cqw] overflow-hidden">
        <div className={`absolute left-[8cqw] top-0 w-[68cqw] rounded-t-[2cqw] p-[0.9cqw] ${BODY}`}>
          <div className={`relative h-[43cqw] rounded-t-[1.1cqw] ${DISPLAY}`}>
            <span className="absolute left-1/2 top-0 h-[1.7cqw] w-[8cqw] -translate-x-1/2 rounded-b-[0.7cqw] bg-black" />
          </div>
        </div>
        <div className={`absolute left-[57cqw] top-[7cqw] w-[31cqw] rounded-[2.4cqw] p-[1.1cqw] ${BODY}`}>
          <div className={`h-[42cqw] rounded-[1.4cqw] ${DISPLAY}`} />
        </div>
        <div className="absolute left-[2cqw] top-[16cqw] w-[14cqw]">
          <div className={`h-[5cqw] rounded-t-[1.4cqw] ${BAND}`} />
          <div className={`relative -my-[0.6cqw] rounded-[3.8cqw] p-[0.8cqw] ${BODY}`}>
            <span className="absolute -right-[1cqw] top-[4.2cqw] h-[3cqw] w-[0.8cqw] rounded-r-[0.5cqw] bg-gray-600" />
            <div className={`h-[14.4cqw] rounded-[2.9cqw] ${DISPLAY}`} />
          </div>
          <div className={`h-[14cqw] ${BAND}`} />
        </div>
        <div className={`absolute left-[80cqw] top-[14cqw] w-[17cqw] rounded-[2.9cqw] p-[0.6cqw] ${BODY}`}>
          <div className={`relative h-[34cqw] rounded-[2.2cqw] ${DISPLAY}`}>
            <span className="absolute left-1/2 top-[0.8cqw] h-[1.4cqw] w-[4.8cqw] -translate-x-1/2 rounded-full bg-black" />
          </div>
        </div>
      </div>
    </div>
  );
}
