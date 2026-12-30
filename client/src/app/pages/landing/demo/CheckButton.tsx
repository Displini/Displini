import { Check } from "lucide-react";

interface CheckButtonProps {
  title: string;
  isDone: boolean;
  onToggle: () => void;
}

export function CheckButton({ title, isDone, onToggle }: CheckButtonProps) {
  return (
    <button
      type="button"
      aria-pressed={isDone}
      aria-label={`${title} done`}
      onClick={onToggle}
      className="group flex h-11 w-11 shrink-0 items-center justify-center rounded-full focus-visible:outline focus-visible:outline-2 focus-visible:outline-gray-900 dark:focus-visible:outline-white"
    >
      <span
        className={`flex h-6 w-6 items-center justify-center rounded-full border-2 transition group-active:scale-90 motion-reduce:transition-none ${
          isDone
            ? "border-gray-900 bg-gray-900 text-white dark:border-white dark:bg-white dark:text-gray-900"
            : "border-gray-500 group-hover:border-gray-900 dark:border-gray-400 dark:group-hover:border-white"
        }`}
      >
        <Check
          aria-hidden="true"
          className={`h-4 w-4 transition-transform duration-300 motion-reduce:transition-none ${isDone ? "scale-100" : "scale-0"}`}
        />
      </span>
    </button>
  );
}
