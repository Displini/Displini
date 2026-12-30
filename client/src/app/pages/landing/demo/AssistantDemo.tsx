import { useState } from "react";
import { clock, freeTime, type DemoReminder, type DemoTask } from "./day";

const QUESTIONS = ["Plan my reminders", "What is left today?", "When am I free?"] as const;
type Question = (typeof QUESTIONS)[number];

export interface Suggestion {
  reminder: DemoReminder;
  start: number;
}

interface AssistantDemoProps {
  tasks: DemoTask[];
  reminders: DemoReminder[];
  now: number;
  onPlan: (suggestion: Suggestion) => void;
}

const LENGTH = 30;
const BUTTON =
  "min-h-11 rounded-lg border border-gray-300 px-3 text-sm font-semibold hover:bg-gray-100 active:opacity-70 focus-visible:outline focus-visible:outline-2 focus-visible:outline-gray-900 dark:border-gray-600 dark:hover:bg-gray-700 dark:focus-visible:outline-white";

/** Puts each open reminder in the first free half hour, one after the other. */
function suggest(tasks: DemoTask[], reminders: DemoReminder[], now: number): Suggestion[] {
  const starts = freeTime(tasks, now).flatMap((slot) =>
    Array.from({ length: Math.floor((slot.end - slot.start) / LENGTH) }, (_, index) => slot.start + index * LENGTH),
  );
  return reminders
    .filter((reminder) => !reminder.isDone)
    .slice(0, starts.length)
    .map((reminder, index) => ({ reminder, start: starts[index] }));
}

export function AssistantDemo({ tasks, reminders, now, onPlan }: AssistantDemoProps) {
  const [question, setQuestion] = useState<Question | null>(null);

  const suggestions = suggest(tasks, reminders, now);
  const open = tasks.filter((task) => !task.isDone).sort((a, b) => a.start - b.start);
  const free = freeTime(tasks, now);

  return (
    <div className="h-full overflow-y-auto p-4 sm:px-6">
      <p className="text-gray-600 dark:text-gray-300">Pick a question to see what the assistant does.</p>
      <div className="mt-4 flex flex-wrap gap-2">
        {QUESTIONS.map((item) => (
          <button
            key={item}
            type="button"
            aria-pressed={question === item}
            onClick={() => setQuestion(item)}
            className={BUTTON}
          >
            {item}
          </button>
        ))}
      </div>
      <div aria-live="polite" className="mt-6">
        {question && (
          <div
            key={question}
            className="space-y-3 duration-300 animate-in fade-in slide-in-from-bottom-2 motion-reduce:animate-none"
          >
            <p className="ml-auto w-fit rounded-xl bg-displini-blue px-4 py-2 text-gray-950">{question}</p>
            <div className="rounded-xl border border-gray-200 px-4 py-3 dark:border-gray-700">
              {question === "Plan my reminders" &&
                (suggestions.length > 0 ? (
                  <>
                    <p>There is room for this today. Nothing changes until you tap Add.</p>
                    <ul className="mt-2">
                      {suggestions.map((suggestion) => (
                        <li
                          key={suggestion.reminder.id}
                          className="flex items-center gap-3 border-t border-gray-200 py-2 dark:border-gray-700"
                        >
                          <span className="min-w-0 flex-1">
                            <span className="block break-words font-semibold">{suggestion.reminder.title}</span>
                            <span className="block text-sm tabular-nums text-gray-600 dark:text-gray-300">
                              {clock(suggestion.start)} to {clock(suggestion.start + LENGTH)}
                            </span>
                          </span>
                          <button
                            type="button"
                            aria-label={`Add ${suggestion.reminder.title}`}
                            onClick={() => onPlan(suggestion)}
                            className={BUTTON}
                          >
                            Add
                          </button>
                        </li>
                      ))}
                    </ul>
                  </>
                ) : (
                  <p>All your reminders have a time now. You'll find them in To Do.</p>
                ))}
              {question === "What is left today?" && (
                <p>
                  {open.length > 0
                    ? `Still open: ${open.map((task) => `${task.title} (${clock(task.start)})`).join(", ")}.`
                    : "Nothing. You finished everything for today."}
                </p>
              )}
              {question === "When am I free?" && (
                <p className="tabular-nums">
                  {free.length > 0
                    ? `You're free from ${free.map((slot) => `${clock(slot.start)} to ${clock(slot.end)}`).join(", ")}.`
                    : "You have no free time left today."}
                </p>
              )}
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
