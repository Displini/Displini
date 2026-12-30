import { colors } from "@/lib/designSystem";

const { features, brand } = colors;

/** Sizes are in cqw, so the devices keep their proportions at every width. */
const WEEK = [
  { day: "Mon", blocks: [{ top: 8, height: 20, color: brand.primary, title: "Work" }, { top: 62, height: 13, color: features.sport, title: "Workout" }] },
  { day: "Tue", blocks: [{ top: 16, height: 13, color: features.food, title: "Dentist" }, { top: 38, height: 24, color: brand.primary, title: "Work" }] },
  { day: "Wed", blocks: [{ top: 8, height: 30, color: brand.primary, title: "Work" }] },
  { day: "Thu", blocks: [{ top: 24, height: 13, color: features.school, title: "Lunch" }, { top: 50, height: 20, color: features.steps, title: "Study" }] },
  { day: "Fri", blocks: [{ top: 8, height: 24, color: brand.primary, title: "Work" }, { top: 58, height: 13, color: features.sport, title: "Workout" }] },
  { day: "Sat", blocks: [{ top: 34, height: 28, color: features.reminders, title: "Birthday" }] },
  { day: "Sun", blocks: [{ top: 20, height: 13, color: features.medication, title: "Run" }] },
];

const TASKS = [
  { title: "Morning run", emoji: "🏃", color: features.medication, isDone: true },
  { title: "Project plan", emoji: "📝", color: features.sport, isDone: true },
  { title: "Lunch", emoji: "🍽️", color: features.school, isDone: false },
  { title: "Dentist", emoji: "🦷", color: brand.primary, isDone: false },
  { title: "Groceries", emoji: "🛒", color: features.food, isDone: false },
];

const SCREEN = "bg-white text-gray-900 dark:bg-gray-900 dark:text-white";
const BODY = "bg-gray-950 dark:bg-gray-700";

function MacBook() {
  return (
    <div className={`absolute left-[14cqw] top-0 w-[72cqw] rounded-t-[2cqw] p-[1cqw] pb-0 ${BODY}`}>
      <div className={`h-[44cqw] overflow-hidden rounded-t-[1.2cqw] ${SCREEN}`}>
        <p className="px-[2cqw] pb-[1cqw] pt-[1.6cqw] text-[1.8cqw] font-semibold">Calendar</p>
        <div className="grid h-full grid-cols-7 border-t border-gray-200 dark:border-gray-700">
          {WEEK.map(({ day, blocks }) => (
            <div key={day} className="relative border-r border-gray-200 last:border-r-0 dark:border-gray-700">
              <span className="block pt-[0.6cqw] text-center text-[1.2cqw] text-gray-600 dark:text-gray-300">{day}</span>
              {blocks.map((block) => (
                <span
                  key={block.top}
                  className="absolute inset-x-[0.4cqw] overflow-hidden rounded-[0.5cqw] px-[0.6cqw] py-[0.3cqw] text-[1.1cqw] font-semibold text-gray-950"
                  style={{ top: `${block.top}%`, height: `${block.height}%`, backgroundColor: block.color }}
                >
                  {block.title}
                </span>
              ))}
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}

function IPhone() {
  return (
    <div className={`absolute left-[66cqw] top-[12cqw] w-[20cqw] rounded-[3cqw] border-[0.3cqw] border-gray-50 p-[0.8cqw] dark:border-gray-900 ${BODY}`}>
      <div className={`relative h-[40cqw] overflow-hidden rounded-[2.2cqw] px-[1.4cqw] pt-[4cqw] ${SCREEN}`}>
        <span className="absolute left-1/2 top-[1cqw] h-[1.5cqw] w-[5cqw] -translate-x-1/2 rounded-full bg-gray-950 dark:bg-gray-700" />
        <p className="text-[1.6cqw] font-semibold">To Do</p>
        <div className="relative mt-[1cqw] pl-[1.6cqw]">
          <span className="absolute bottom-0 left-0 top-0 w-[0.5cqw] rounded-full bg-gray-200 dark:bg-gray-700">
            <span className="block h-1/2 rounded-full bg-displini-blue" />
          </span>
          {TASKS.map((task) => (
            <div key={task.title} className="flex items-center gap-[0.8cqw] py-[0.8cqw]">
              <span
                className="flex h-[2.8cqw] w-[2.8cqw] shrink-0 items-center justify-center rounded-full text-[1.4cqw]"
                style={{ backgroundColor: task.color }}
              >
                {task.emoji}
              </span>
              <span className={`flex-1 truncate text-[1.3cqw] font-semibold ${task.isDone ? "line-through" : ""}`}>{task.title}</span>
              <span
                className={`h-[1.5cqw] w-[1.5cqw] shrink-0 rounded-full border-[0.2cqw] border-gray-900 dark:border-white ${
                  task.isDone ? "bg-gray-900 dark:bg-white" : ""
                }`}
              />
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}

function AppleWatch() {
  return (
    <div className="absolute left-[13cqw] top-[17cqw] w-[15cqw]">
      <div className="mx-auto h-[5cqw] w-[10cqw] rounded-t-[1.4cqw] bg-gray-700 dark:bg-gray-600" />
      <div className={`relative -my-[0.6cqw] h-[18cqw] rounded-[4cqw] border-[0.3cqw] border-gray-50 p-[0.9cqw] dark:border-gray-900 ${BODY}`}>
        <span className="absolute -right-[0.9cqw] top-[4cqw] h-[3cqw] w-[0.9cqw] rounded-r-[0.5cqw] bg-gray-700 dark:bg-gray-600" />
        <div className="flex h-full flex-col justify-center rounded-[3cqw] bg-black px-[1.5cqw] text-white">
          <p className="text-[1.3cqw] text-gray-300">Next</p>
          <p className="text-[1.9cqw] font-semibold leading-tight">Lunch with Sam</p>
          <p className="mt-[0.4cqw] text-[1.4cqw] tabular-nums text-gray-300">12:30 to 13:15</p>
          <span className="mt-[1.4cqw] block h-[0.8cqw] rounded-full bg-gray-700">
            <span className="block h-full w-2/5 rounded-full bg-displini-blue" />
          </span>
          <p className="mt-[0.6cqw] text-[1.2cqw] tabular-nums text-gray-300">2 of 5 done</p>
        </div>
      </div>
      <div className="mx-auto h-[14cqw] w-[10cqw] bg-gray-700 dark:bg-gray-600" />
    </div>
  );
}

/** An Apple Watch, a MacBook and an iPhone that rise from behind the footer. */
export function DevicePreviews() {
  return (
    <div
      role="img"
      aria-label="Example of Displini on an Apple Watch, a MacBook and an iPhone"
      className="mx-[-16%] mt-12 [container-type:inline-size] sm:mx-0 md:mt-16"
    >
      <div aria-hidden="true" className="relative h-[42cqw] overflow-hidden">
        <MacBook />
        <AppleWatch />
        <IPhone />
      </div>
    </div>
  );
}
