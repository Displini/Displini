import { Fragment } from "react";
import { CheckButton } from "./CheckButton";
import { BEDTIME, WAKE_UP, clock, duration, type DemoTask } from "./day";

const STRIPES = "bg-[repeating-linear-gradient(135deg,theme(colors.displini.blue)_0_3px,transparent_3px_6px)]";

interface StretchProps {
  start: number;
  end: number;
  now: number;
  /** Fills the whole piece of the bar, whatever the time is. */
  isDone?: boolean;
  isTask?: boolean;
  className?: string;
  children: React.ReactNode;
}

/** One piece of the day: the time, its part of the bar, and what is planned. The pieces join into one line. */
function Stretch({ start, end, now, isDone = false, isTask = false, className = "", children }: StretchProps) {
  const progress = Math.min(Math.max((now - start) / (end - start), 0), 1);
  const isNow = now >= start && now < end;
  const isMissed = isTask && progress === 1 && !isDone;
  const fill = isDone ? 1 : isMissed ? 0 : progress;
  // The current time takes the place of a start time it would cover.
  const showsStart = isTask && !(isNow && progress < 0.8);

  return (
    <li className={`relative flex gap-3 ${className}`}>
      <span aria-hidden="true" className="relative w-10 shrink-0 text-right text-xs tabular-nums">
        {showsStart && <span className="absolute right-0 top-4 text-gray-600 dark:text-gray-300">{clock(start)}</span>}
        {isNow && (
          <span className="absolute right-0 -translate-y-1/2 font-bold" style={{ top: `${progress * 100}%` }}>
            {clock(now)}
          </span>
        )}
      </span>
      <span aria-hidden="true" className="relative w-1.5 shrink-0 bg-gray-200 dark:bg-gray-700">
        {isMissed && <span className={`absolute inset-0 ${STRIPES}`} />}
        <span
          className="absolute inset-0 origin-top bg-displini-blue transition-transform duration-700 ease-out motion-reduce:transition-none"
          style={{ transform: `scaleY(${fill})` }}
        />
        {isNow && (
          <span
            className="absolute left-1/2 z-10 h-4 w-4 -translate-x-1/2 -translate-y-1/2 rounded-full border-[3px] border-white bg-displini-blue dark:border-gray-800"
            style={{ top: `${progress * 100}%` }}
          />
        )}
      </span>
      {children}
    </li>
  );
}

function DayEnd({
  title,
  emoji,
  minute,
  isReached,
}: {
  title: string;
  emoji: string;
  minute: number;
  isReached: boolean;
}) {
  return (
    <li className="flex h-7 items-center gap-3 text-sm">
      <span className="w-10 shrink-0 -translate-x-1 text-right text-xs tabular-nums text-gray-600 dark:text-gray-300">
        {clock(minute)}
      </span>
      <span aria-hidden="true" className="relative w-1.5 shrink-0">
        <span
          className={`absolute left-1/2 top-1/2 flex h-6 w-6 -translate-x-1/2 -translate-y-1/2 items-center justify-center rounded-full text-sm ${
            isReached ? "bg-displini-blue" : "bg-gray-200 dark:bg-gray-700"
          }`}
        >
          {emoji}
        </span>
      </span>
      <span className="pl-3">{title}</span>
    </li>
  );
}

interface ToDoDemoProps {
  tasks: DemoTask[];
  now: number;
  onToggle: (id: string) => void;
}

export function ToDoDemo({ tasks, now, onToggle }: ToDoDemoProps) {
  const day = [...tasks].sort((a, b) => a.start - b.start);

  return (
    <ol>
      <DayEnd title="Wake up" emoji="☀️" minute={WAKE_UP} isReached />
      {day.map((task, index) => {
        const freeFrom = index === 0 ? WAKE_UP : day[index - 1].end;
        const isNow = now >= task.start && now < task.end;
        return (
          <Fragment key={task.id}>
            {task.start > freeFrom && (
              <Stretch start={freeFrom} end={task.start} now={now} className="h-9">
                <span className="self-center pl-3 text-xs tabular-nums text-gray-600 dark:text-gray-300">
                  {duration(task.start - freeFrom)} free
                </span>
              </Stretch>
            )}
            <Stretch start={task.start} end={task.end} now={now} isDone={task.isDone} isTask>
              <div
                className={`my-0.5 flex min-w-0 flex-1 items-center gap-3 rounded-lg border py-1 pl-2 ${
                  isNow ? "border-gray-200 bg-gray-50 dark:border-gray-600 dark:bg-gray-900" : "border-transparent"
                }`}
              >
                <span
                  aria-hidden="true"
                  className={`flex h-9 w-9 shrink-0 items-center justify-center rounded-full transition-opacity motion-reduce:transition-none ${
                    task.isDone ? "opacity-50" : ""
                  }`}
                  style={{ backgroundColor: task.color }}
                >
                  {task.emoji}
                </span>
                <span className="min-w-0 flex-1">
                  <span
                    className={`block font-semibold ${task.isDone ? "text-gray-600 line-through dark:text-gray-300" : ""}`}
                  >
                    {task.title}
                  </span>
                  <span className="block text-xs tabular-nums text-gray-600 dark:text-gray-300">
                    {clock(task.start)} to {clock(task.end)}
                    {isNow && !task.isDone && `, ${duration(task.end - now)} left`}
                  </span>
                </span>
                <CheckButton title={task.title} isDone={task.isDone} onToggle={() => onToggle(task.id)} />
              </div>
            </Stretch>
          </Fragment>
        );
      })}
      {BEDTIME > day[day.length - 1].end && (
        <Stretch start={day[day.length - 1].end} end={BEDTIME} now={now} className="h-9">
          <span className="self-center pl-3 text-xs tabular-nums text-gray-600 dark:text-gray-300">
            {duration(BEDTIME - day[day.length - 1].end)} free
          </span>
        </Stretch>
      )}
      <DayEnd title="Sleep" emoji="🌙" minute={BEDTIME} isReached={false} />
    </ol>
  );
}
