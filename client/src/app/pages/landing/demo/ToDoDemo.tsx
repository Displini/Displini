import { useEffect, useRef, useState } from "react";
import { Flag, Plus } from "lucide-react";
import { CheckButton } from "./CheckButton";
import { BEDTIME, WAKE_UP, clock, duration, type DemoTask } from "./day";

const STRIPES = "bg-[repeating-linear-gradient(135deg,theme(colors.displini.blue)_0_4px,transparent_4px_8px)]";
const LINE = "absolute left-[3.625rem] w-[5px]";
const MUTED = "text-gray-600 dark:text-gray-300";

interface RowProps {
  start: number;
  end: number;
  now: number;
  /** Set only for a task. A task that is over and not done was missed, and shows stripes. */
  isDone?: boolean;
  height: number;
  children: React.ReactNode;
}

/** One stretch of the day. Like in the app, the line fills up to the current time and never past it. */
function Row({ start, end, now, isDone, height, children }: RowProps) {
  const progress = Math.min(Math.max((now - start) / (end - start), 0), 1);
  const isNow = now >= start && now < end;
  const isMissed = isDone === false && progress === 1;
  // The current time takes the place of a label it would cover.
  const nowTop = Math.min(Math.max(height * progress - 9, 0), height - 18);
  const showsStart = isDone !== undefined && !(isNow && nowTop < 38);
  const showsEnd = isDone !== undefined && !(isNow && nowTop > height - 36);

  // What is going on is full up to now already, so it fills again when it is ticked off.
  const [sweeps, setSweeps] = useState(0);
  const wasDone = useRef(isDone);
  useEffect(() => {
    if (isDone && !wasDone.current && isNow) setSweeps((count) => count + 1);
    wasDone.current = isDone;
  }, [isDone, isNow]);

  return (
    <li className="relative flex items-stretch pl-[4.75rem]" style={{ height }}>
      <span aria-hidden="true" className="absolute inset-y-0 left-0 w-12 text-right text-xs tabular-nums">
        {showsStart && <span className={`absolute right-0 top-[18px] ${MUTED}`}>{clock(start)}</span>}
        {showsEnd && <span className={`absolute bottom-0 right-0 ${MUTED}`}>{clock(end)}</span>}
        {isNow && (
          <span className="absolute right-0 font-bold leading-[18px]" style={{ top: nowTop }}>
            {clock(now)}
          </span>
        )}
      </span>
      <span aria-hidden="true" className={`${LINE} inset-y-0 bg-gray-200 dark:bg-gray-700`}>
        {isDone !== undefined && progress === 1 && <span className={`absolute inset-0 ${STRIPES}`} />}
        <span
          key={sweeps}
          className={`absolute inset-0 origin-top bg-displini-blue transition-transform duration-700 ease-out motion-reduce:transition-none ${
            sweeps > 0 ? "animate-fill-down motion-reduce:animate-none" : ""
          }`}
          style={{ transform: `scaleY(${isMissed ? 0 : progress})` }}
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

function DayEnd({ title, emoji, minute }: { title: string; emoji: string; minute: number }) {
  const isWake = minute === WAKE_UP;
  const color = isWake ? "bg-displini-blue" : "bg-gray-200 dark:bg-gray-700";
  return (
    <li className="relative flex h-10 items-center pl-[5.25rem] text-sm">
      <span className={`absolute left-0 w-11 text-right text-xs tabular-nums ${MUTED}`}>{clock(minute)}</span>
      <span aria-hidden="true" className={`${LINE} h-1/2 ${isWake ? "bottom-0" : "top-0"} ${color}`} />
      <span
        aria-hidden="true"
        className={`absolute left-[3.78rem] flex h-[26px] w-[26px] -translate-x-1/2 items-center justify-center rounded-full text-[15px] ${color}`}
      >
        {emoji}
      </span>
      {title}
    </li>
  );
}

/** The seven days around today. The ring around today fills with each task that is done. */
function DayStrip({ fraction }: { fraction: number }) {
  const today = new Date();
  const days = [-3, -2, -1, 0, 1, 2, 3].map(
    (offset) => new Date(today.getFullYear(), today.getMonth(), today.getDate() + offset),
  );
  return (
    <div aria-hidden="true" className="grid shrink-0 grid-cols-7 border-b border-gray-200 px-2 pb-2 pt-3 text-center dark:border-gray-700">
      {days.map((day, index) => {
        const isToday = index === 3;
        return (
          <span key={index} className="flex flex-col items-center gap-1">
            <span className={`text-[11px] leading-4 ${isToday ? "font-bold" : MUTED}`}>
              {day.toLocaleDateString("en-GB", { weekday: "short" })}
            </span>
            <span className="relative flex h-9 w-9 items-center justify-center">
              <svg viewBox="0 0 36 36" className="absolute inset-0 -rotate-90 fill-none">
                <circle cx="18" cy="18" r="16.5" strokeWidth="3" className="stroke-gray-200 dark:stroke-gray-700" />
                <circle
                  cx="18"
                  cy="18"
                  r="16.5"
                  strokeWidth="3"
                  strokeLinecap="round"
                  pathLength="100"
                  strokeDasharray="100"
                  // Yesterday and the days before are examples too: everything done, or nearly.
                  strokeDashoffset={100 - 100 * (isToday ? fraction : [1, 0.6, 1][index] ?? 0)}
                  className={`stroke-displini-blue transition-[stroke-dashoffset] duration-700 ease-out motion-reduce:transition-none ${
                    (isToday && fraction === 0) || index > 3 ? "opacity-0" : ""
                  }`}
                />
              </svg>
              <span className={`tabular-nums ${isToday ? "text-lg font-bold" : `text-sm ${MUTED}`}`}>{day.getDate()}</span>
            </span>
          </span>
        );
      })}
    </div>
  );
}

const taskHeight = (task: DemoTask) => Math.min(120, Math.max(76, 40 + (task.end - task.start) * 0.75));
const gapHeight = (minutes: number) => Math.min(72, Math.max(40, minutes * 0.6));

interface ToDoDemoProps {
  tasks: DemoTask[];
  now: number;
  onToggle: (id: string) => void;
  /** Adds a task of half an hour from this minute. */
  onAdd: (start: number) => void;
}

/** One day like on the iPhone: the days on top and the timeline below, which opens at the current time. */
export function ToDoDemo({ tasks, now, onToggle, onAdd }: ToDoDemoProps) {
  const scroller = useRef<HTMLDivElement>(null);
  const day = [...tasks].sort((a, b) => a.start - b.start);

  // The pieces from waking up to going to bed: the tasks, and the free time between them.
  const pieces: { start: number; end: number; task?: DemoTask }[] = [];
  let from = WAKE_UP;
  for (const task of day) {
    if (task.start > from) pieces.push({ start: from, end: task.start });
    pieces.push({ start: task.start, end: task.end, task });
    from = task.end;
  }
  if (from < BEDTIME) pieces.push({ start: from, end: BEDTIME });

  useEffect(() => {
    const element = scroller.current;
    if (!element) return;
    let top = 60;
    for (const { start, end, task } of pieces) {
      const height = task ? taskHeight(task) : gapHeight(end - start);
      if (now < end) {
        top += (height * Math.max(now - start, 0)) / (end - start);
        break;
      }
      top += height;
    }
    element.scrollTop = top - element.clientHeight * 0.6;
    // Only when it opens, so it doesn't move away while someone scrolls.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  return (
    <div className="flex h-full flex-col">
      <DayStrip fraction={tasks.filter((task) => task.isDone).length / tasks.length} />
      <div ref={scroller} className="min-h-0 flex-1 overflow-y-auto">
        <ol className="px-2 py-3 sm:px-4">
          <DayEnd title="Wake up" emoji="☀️" minute={WAKE_UP} />
          {pieces.map(({ start, end, task }) => {
            const isNow = now >= start && now < end;
            if (!task) {
              const freeStart = Math.max(start, Math.ceil(now / 15) * 15);
              const height = gapHeight(end - start);
              return (
                <Row key={`free-${end}`} start={start} end={end} now={now} height={height}>
                  <span className={`flex items-center gap-2 pl-2 text-xs tabular-nums ${MUTED}`}>
                    {duration(isNow ? end - now : end - start)} free
                    {end - freeStart >= 30 && (
                      <button
                        type="button"
                        onClick={() => onAdd(freeStart)}
                        className="inline-flex min-h-8 items-center gap-1 rounded-lg border border-gray-200 bg-white px-2 font-semibold text-gray-900 hover:bg-gray-100 focus-visible:outline focus-visible:outline-2 focus-visible:outline-gray-900 active:opacity-70 dark:border-gray-600 dark:bg-gray-900 dark:text-white dark:hover:bg-gray-700 dark:focus-visible:outline-white"
                      >
                        <Plus aria-hidden="true" className="h-3.5 w-3.5" />
                        Add task
                      </button>
                    )}
                  </span>
                </Row>
              );
            }
            return (
              <Row key={task.id} start={start} end={end} now={now} isDone={task.isDone} height={taskHeight(task)}>
                <div
                  className={`my-1 flex min-w-0 flex-1 items-start gap-3 rounded-xl border p-2 ${
                    isNow ? "border-gray-200 bg-gray-50 dark:border-gray-600 dark:bg-gray-900" : "border-transparent"
                  }`}
                >
                  <span aria-hidden="true" className="relative shrink-0">
                    <span
                      className={`flex h-11 w-11 items-center justify-center rounded-full text-xl transition-opacity motion-reduce:transition-none ${
                        task.isDone ? "opacity-50" : ""
                      }`}
                      style={{ backgroundColor: task.color }}
                    >
                      {task.emoji}
                    </span>
                    {task.isImportant && (
                      <Flag className="absolute -left-1 -top-1 h-4 w-4 fill-current text-red-600 dark:text-red-400" />
                    )}
                  </span>
                  <span className="min-w-0 flex-1">
                    <span className={`block truncate font-semibold ${task.isDone ? `line-through ${MUTED}` : ""}`}>
                      {task.title}
                      {task.isImportant && <span className="sr-only">, high priority</span>}
                    </span>
                    <span className={`block text-xs tabular-nums ${MUTED}`}>
                      {clock(start)} – {clock(end)}, {isNow && !task.isDone ? `${duration(end - now)} left` : duration(end - start)}
                    </span>
                  </span>
                  <CheckButton title={task.title} isDone={task.isDone} onToggle={() => onToggle(task.id)} />
                </div>
              </Row>
            );
          })}
          <DayEnd title="Sleep" emoji="🌕" minute={BEDTIME} />
        </ol>
      </div>
    </div>
  );
}
