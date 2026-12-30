import { useState } from "react";
import { CheckButton } from "./CheckButton";
import type { DemoReminder } from "./day";

interface RemindersDemoProps {
  reminders: DemoReminder[];
  onToggle: (id: string) => void;
  onAdd: (title: string) => void;
}

export function RemindersDemo({ reminders, onToggle, onAdd }: RemindersDemoProps) {
  const [title, setTitle] = useState("");

  const add = (event: React.FormEvent) => {
    event.preventDefault();
    if (!title.trim()) return;
    onAdd(title.trim());
    setTitle("");
  };

  return (
    <>
      <form onSubmit={add} className="flex gap-2">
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
          type="submit"
          disabled={!title.trim()}
          className="h-11 rounded-lg bg-gray-900 px-4 font-semibold text-white hover:bg-gray-700 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-gray-900 active:opacity-80 disabled:cursor-not-allowed disabled:bg-gray-200 disabled:text-gray-600 dark:bg-white dark:text-gray-900 dark:hover:bg-gray-200 dark:focus-visible:outline-white dark:disabled:bg-gray-700 dark:disabled:text-gray-300"
        >
          Add
        </button>
      </form>
      <ul className="mt-4">
        {reminders.map((reminder) => (
          <li key={reminder.id} className="flex items-center gap-3 border-b border-gray-200 py-2 dark:border-gray-700">
            <span aria-hidden="true" className="w-9 text-center text-lg">
              {reminder.emoji}
            </span>
            <span
              className={`min-w-0 flex-1 break-words font-semibold ${
                reminder.isDone ? "text-gray-600 line-through dark:text-gray-300" : ""
              }`}
            >
              {reminder.title}
            </span>
            <CheckButton title={reminder.title} isDone={reminder.isDone} onToggle={() => onToggle(reminder.id)} />
          </li>
        ))}
      </ul>
      {reminders.length === 0 && (
        <p className="py-4 text-gray-600 dark:text-gray-300">Everything has a time now. You'll find it in To Do.</p>
      )}
    </>
  );
}
