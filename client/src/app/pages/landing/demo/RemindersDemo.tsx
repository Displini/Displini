import { useState } from "react";
import { Flag } from "lucide-react";
import { CheckButton } from "./CheckButton";
import type { DemoReminder } from "./day";

interface RemindersDemoProps {
  reminders: DemoReminder[];
  onToggle: (id: string) => void;
  onAdd: (title: string, isImportant: boolean) => void;
}

export function RemindersDemo({ reminders, onToggle, onAdd }: RemindersDemoProps) {
  const [title, setTitle] = useState("");
  const [isImportant, setIsImportant] = useState(false);

  const add = (event: React.FormEvent) => {
    event.preventDefault();
    if (!title.trim()) return;
    onAdd(title.trim(), isImportant);
    setTitle("");
    setIsImportant(false);
  };

  return (
    <div className="flex h-full flex-col px-4 pt-4 sm:px-6">
      <form onSubmit={add} className="flex shrink-0 gap-2">
        <input
          value={title}
          onChange={(event) => setTitle(event.target.value)}
          maxLength={60}
          autoComplete="off"
          aria-label="New reminder"
          placeholder="New reminder"
          className="h-11 min-w-0 flex-1 rounded-lg border border-gray-500 bg-transparent px-3 text-base placeholder:text-gray-600 focus-visible:outline focus-visible:outline-2 focus-visible:outline-gray-900 dark:border-gray-400 dark:placeholder:text-gray-300 dark:focus-visible:outline-white"
        />
        <button
          type="button"
          aria-pressed={isImportant}
          aria-label="High priority"
          title="High priority"
          onClick={() => setIsImportant(!isImportant)}
          className="flex h-11 w-11 shrink-0 items-center justify-center rounded-lg border border-gray-500 hover:bg-gray-100 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-gray-900 active:opacity-70 dark:border-gray-400 dark:hover:bg-gray-700 dark:focus-visible:outline-white"
        >
          <Flag aria-hidden="true" className={`h-5 w-5 ${isImportant ? "fill-current text-red-600 dark:text-red-400" : ""}`} />
        </button>
        <button
          type="submit"
          disabled={!title.trim()}
          className="h-11 rounded-lg bg-gray-900 px-4 font-semibold text-white hover:bg-gray-700 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-gray-900 active:opacity-80 disabled:cursor-not-allowed disabled:bg-gray-200 disabled:text-gray-600 dark:bg-white dark:text-gray-900 dark:hover:bg-gray-200 dark:focus-visible:outline-white dark:disabled:bg-gray-700 dark:disabled:text-gray-300"
        >
          Add
        </button>
      </form>
      <ul className="-mx-4 mt-3 min-h-0 flex-1 overflow-y-auto px-4 sm:-mx-6 sm:px-6">
        {reminders.map((reminder) => (
          <li
            key={reminder.id}
            className="flex items-center gap-3 border-b border-gray-200 py-2 duration-300 animate-in fade-in last:border-b-0 motion-reduce:animate-none dark:border-gray-700"
          >
            <span aria-hidden="true" className="w-9 shrink-0 text-center text-2xl">
              {reminder.emoji}
            </span>
            <span className="min-w-0 flex-1">
              <span
                className={`block break-words font-semibold ${
                  reminder.isDone ? "text-gray-600 line-through dark:text-gray-300" : ""
                }`}
              >
                {reminder.title}
              </span>
              <span className="flex items-center gap-1 text-sm text-gray-600 dark:text-gray-300">
                {reminder.isImportant && (
                  <Flag aria-hidden="true" className="h-3.5 w-3.5 fill-current text-red-600 dark:text-red-400" />
                )}
                {reminder.isImportant ? "High priority" : "Normal priority"}
              </span>
            </span>
            <CheckButton title={reminder.title} isDone={reminder.isDone} onToggle={() => onToggle(reminder.id)} />
          </li>
        ))}
      </ul>
      {reminders.length === 0 && (
        <p className="flex-1 text-gray-600 dark:text-gray-300">Everything has a time now. You'll find it in To Do.</p>
      )}
    </div>
  );
}
