import { useState } from "react";
import { Check } from "lucide-react";

interface PreviewTask {
  id: string;
  emoji: string;
  color: string;
  title: string;
  start: string;
  time: string;
  isPast: boolean;
}

const TASKS: PreviewTask[] = [
  { id: "workout", emoji: "💪", color: "bg-emerald-300", title: "Workout", start: "08:00", time: "08:00 to 09:00", isPast: true },
  { id: "plan", emoji: "📚", color: "bg-orange-400", title: "Write project plan", start: "10:30", time: "10:30 to 12:00", isPast: true },
  { id: "lunch", emoji: "🍽️", color: "bg-yellow-300", title: "Lunch with Sam", start: "12:00", time: "12:00 to 13:00", isPast: false },
  { id: "dentist", emoji: "📞", color: "bg-violet-300", title: "Call the dentist", start: "13:00", time: "13:00 to 13:30", isPast: false },
  { id: "groceries", emoji: "🛒", color: "bg-displini-blue", title: "Groceries", start: "15:30", time: "15:30 to 16:15", isPast: false },
];

/** An example day in the app's own look. The tasks can be ticked off. */
export function DayPreview() {
  const [done, setDone] = useState<string[]>(["workout"]);

  const toggle = (id: string) =>
    setDone((current) => (current.includes(id) ? current.filter((item) => item !== id) : [...current, id]));

  return (
    <figure className="rounded-xl border border-gray-200 bg-white p-4 dark:border-gray-700 dark:bg-gray-800 sm:p-6">
      <figcaption className="flex items-baseline justify-between gap-4 border-b border-gray-200 pb-4 dark:border-gray-700">
        <span className="font-semibold">An example day</span>
        <span className="text-sm tabular-nums text-gray-600 dark:text-gray-300" aria-live="polite">
          {done.length} of {TASKS.length} done
        </span>
      </figcaption>
      <ol className="pt-4">
        {TASKS.map((task) => {
          const isDone = done.includes(task.id);
          return (
            <li key={task.id} className="flex gap-3 sm:gap-4">
              <span className="w-11 shrink-0 pt-3 text-sm tabular-nums text-gray-600 dark:text-gray-300" aria-hidden="true">
                {task.start}
              </span>
              <span
                aria-hidden="true"
                className={`w-1 shrink-0 ${task.isPast ? "bg-displini-blue" : "bg-gray-200 dark:bg-gray-700"}`}
              />
              <span className="flex min-w-0 flex-1 items-center gap-3 py-3 sm:gap-4">
                <span
                  aria-hidden="true"
                  className={`flex h-10 w-10 shrink-0 items-center justify-center rounded-full text-lg ${task.color}`}
                >
                  {task.emoji}
                </span>
                <span className="min-w-0 flex-1">
                  <span className={`block font-semibold ${isDone ? "text-gray-600 line-through dark:text-gray-300" : ""}`}>
                    {task.title}
                  </span>
                  <span className="block text-sm tabular-nums text-gray-600 dark:text-gray-300">{task.time}</span>
                </span>
                <button
                  type="button"
                  aria-pressed={isDone}
                  aria-label={`${task.title} done`}
                  onClick={() => toggle(task.id)}
                  className="group flex h-11 w-11 shrink-0 items-center justify-center rounded-full focus-visible:outline focus-visible:outline-2 focus-visible:outline-gray-900 dark:focus-visible:outline-white"
                >
                  <span
                    className={`flex h-6 w-6 items-center justify-center rounded-full border-2 transition-colors group-active:scale-90 motion-reduce:transition-none ${
                      isDone
                        ? "border-gray-900 bg-gray-900 text-white dark:border-white dark:bg-white dark:text-gray-900"
                        : "border-gray-500 group-hover:border-gray-900 dark:border-gray-400 dark:group-hover:border-white"
                    }`}
                  >
                    {isDone && <Check className="h-4 w-4" aria-hidden="true" />}
                  </span>
                </button>
              </span>
            </li>
          );
        })}
      </ol>
    </figure>
  );
}
