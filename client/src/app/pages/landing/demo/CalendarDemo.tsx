import { useState } from "react";
import { colors } from "@/lib/designSystem";
import { clock, type DemoTask } from "./day";

interface Entry {
  title: string;
  color: string;
  start: number;
  end: number;
}

const { features, brand } = colors;

/** What the other days of the example month hold, by weekday and by date. */
function entriesOn(date: Date): Entry[] {
  const entries: Entry[] = [];
  const weekday = date.getDay();
  if (weekday === 1 || weekday === 3)
    entries.push({ title: "Team meeting", color: brand.primary, start: 570, end: 600 });
  if (weekday === 2 || weekday === 5) entries.push({ title: "Workout", color: features.sport, start: 1080, end: 1140 });
  if (date.getDate() === 12)
    entries.push({ title: "Birthday Noor", color: features.reminders, start: 1140, end: 1320 });
  if (date.getDate() === 21) entries.push({ title: "Train to Paris", color: features.steps, start: 495, end: 700 });
  return entries;
}

export function CalendarDemo({ tasks }: { tasks: DemoTask[] }) {
  const today = new Date();
  const year = today.getFullYear();
  const month = today.getMonth();
  const [selected, setSelected] = useState(today.getDate());

  const emptyCells = (new Date(year, month, 1).getDay() + 6) % 7;
  const dayCount = new Date(year, month + 1, 0).getDate();
  const entriesFor = (day: number): Entry[] =>
    day === today.getDate() ? [...tasks].sort((a, b) => a.start - b.start) : entriesOn(new Date(year, month, day));
  const agenda = entriesFor(selected);

  return (
    <div className="h-full overflow-y-auto px-4 py-3 sm:px-6">
      <p className="font-semibold">{today.toLocaleDateString("en-GB", { month: "long", year: "numeric" })}</p>
      <div aria-hidden="true" className="mt-2 grid grid-cols-7 text-center text-xs text-gray-600 dark:text-gray-300">
        {["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"].map((name) => (
          <span key={name}>{name}</span>
        ))}
      </div>
      <div className="mt-1 grid grid-cols-7">
        {Array.from({ length: dayCount }, (_, index) => index + 1).map((day) => {
          const isSelected = day === selected;
          const isToday = day === today.getDate();
          const entries = entriesFor(day);
          return (
            <button
              key={day}
              type="button"
              aria-pressed={isSelected}
              aria-label={`${new Date(year, month, day).toLocaleDateString("en-GB", { weekday: "long", day: "numeric", month: "long" })}, ${entries.length} planned`}
              onClick={() => setSelected(day)}
              style={day === 1 ? { gridColumnStart: emptyCells + 1 } : undefined}
              className="group flex h-10 flex-col items-center justify-center gap-0.5 rounded-lg focus-visible:outline focus-visible:outline-2 focus-visible:outline-gray-900 dark:focus-visible:outline-white"
            >
              <span
                className={`flex h-7 w-7 items-center justify-center rounded-full text-sm tabular-nums ${
                  isSelected
                    ? "bg-gray-900 font-bold text-white dark:bg-white dark:text-gray-900"
                    : `group-hover:bg-gray-200 group-active:opacity-70 dark:group-hover:bg-gray-700 ${isToday ? "font-bold underline" : ""}`
                }`}
              >
                {day}
              </span>
              <span aria-hidden="true" className="flex h-1.5 gap-0.5">
                {entries.slice(0, 3).map((entry) => (
                  <span
                    key={entry.title}
                    className="h-1.5 w-1.5 rounded-full"
                    style={{ backgroundColor: entry.color }}
                  />
                ))}
              </span>
            </button>
          );
        })}
      </div>
      <ul aria-live="polite" className="mt-3 border-t border-gray-200 pt-2 dark:border-gray-700">
        {agenda.map((entry) => (
          <li key={entry.title} className="flex items-center gap-3 py-1 text-sm">
            <span
              aria-hidden="true"
              className="h-5 w-1 shrink-0 rounded-full"
              style={{ backgroundColor: entry.color }}
            />
            <span className="min-w-0 flex-1 truncate">{entry.title}</span>
            <span className="tabular-nums text-gray-600 dark:text-gray-300">
              {clock(entry.start)} to {clock(entry.end)}
            </span>
          </li>
        ))}
        {agenda.length === 0 && <li className="py-1 text-sm text-gray-600 dark:text-gray-300">Nothing planned</li>}
      </ul>
    </div>
  );
}
