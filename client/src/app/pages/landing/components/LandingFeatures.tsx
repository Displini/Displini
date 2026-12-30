import { useRef, useState } from "react";
import { colors } from "@/lib/designSystem";
import { PLANNER_PARTS, type PlannerPart } from "../constants";
import { AssistantDemo, type Suggestion } from "../demo/AssistantDemo";
import { CalendarDemo } from "../demo/CalendarDemo";
import { RemindersDemo } from "../demo/RemindersDemo";
import { ToDoDemo } from "../demo/ToDoDemo";
import { FIRST_REMINDERS, clock, extraTask, randomEmoji, startDay, useClock } from "../demo/day";

/** The four tabs of the planner. All of them work on the same example day. */
export function LandingFeatures() {
  const now = useClock();
  const [active, setActive] = useState<PlannerPart>("todo");
  const [tasks, setTasks] = useState(() => startDay(now));
  const [reminders, setReminders] = useState(FIRST_REMINDERS);
  const tabs = useRef<Partial<Record<PlannerPart, HTMLButtonElement | null>>>({});

  const flip = <Item extends { id: string; isDone: boolean }>(items: Item[], id: string) =>
    items.map((item) => (item.id === id ? { ...item, isDone: !item.isDone } : item));

  const plan = ({ reminder, start }: Suggestion) => {
    setReminders((current) => current.filter((item) => item.id !== reminder.id));
    setTasks((current) => [
      ...current,
      { ...reminder, color: colors.features.steps, start, end: start + 30 },
    ]);
  };

  const moveFocus = (event: React.KeyboardEvent) => {
    const step = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[event.key];
    if (!step) return;
    event.preventDefault();
    const index = PLANNER_PARTS.findIndex((part) => part.id === active);
    const next = PLANNER_PARTS[(index + step + PLANNER_PARTS.length) % PLANNER_PARTS.length].id;
    setActive(next);
    tabs.current[next]?.focus();
  };

  const panels: Record<PlannerPart, React.ReactNode> = {
    reminders: (
      <RemindersDemo
        reminders={reminders}
        onToggle={(id) => setReminders((current) => flip(current, id))}
        onAdd={(title, isImportant) =>
          setReminders((current) => [
            { id: `${Date.now()}`, emoji: randomEmoji(current), title, isImportant, isDone: false },
            ...current,
          ])
        }
      />
    ),
    todo: (
      <ToDoDemo
        tasks={tasks}
        now={now}
        onToggle={(id) => setTasks((current) => flip(current, id))}
        onAdd={(start) => setTasks((current) => [...current, extraTask(current.length, start)])}
      />
    ),
    calendar: <CalendarDemo tasks={tasks} />,
    ai: <AssistantDemo tasks={tasks} reminders={reminders} now={now} onPlan={plan} />,
  };
  const activePart = PLANNER_PARTS.find((part) => part.id === active)!;
  const doneCount = tasks.filter((task) => task.isDone).length;

  return (
    <section id="features" data-section="features" className="mx-auto max-w-6xl px-6 py-16 md:py-24">
      <div className="grid gap-6 lg:grid-cols-12 lg:gap-16">
        <div className="lg:col-span-6">
          <h2 className="max-w-[18ch] text-3xl font-medium leading-tight tracking-tight [text-wrap:balance] md:text-4xl">
            See your whole day in one place
          </h2>
          <div
            role="tablist"
            aria-label="Parts of the planner"
            onKeyDown={moveFocus}
            className="mt-8 grid grid-cols-4 gap-1 lg:grid-cols-1 lg:gap-2"
          >
            {PLANNER_PARTS.map(({ id, icon: Icon, title, description }) => {
              const isActive = id === active;
              return (
                <button
                  key={id}
                  ref={(element) => {
                    tabs.current[id] = element;
                  }}
                  type="button"
                  role="tab"
                  id={`tab-${id}`}
                  aria-selected={isActive}
                  aria-controls={`panel-${id}`}
                  tabIndex={isActive ? 0 : -1}
                  onClick={() => setActive(id)}
                  className={`flex min-h-16 flex-col items-center justify-center gap-1 rounded-xl border px-1 py-2 text-center transition-colors focus-visible:outline focus-visible:outline-2 focus-visible:outline-gray-900 active:opacity-80 motion-reduce:transition-none dark:focus-visible:outline-white lg:flex-row lg:items-start lg:justify-start lg:gap-4 lg:p-4 lg:text-left ${
                    isActive
                      ? "border-gray-900 bg-white dark:border-white dark:bg-gray-800"
                      : "border-transparent hover:bg-gray-200 dark:hover:bg-gray-800"
                  }`}
                >
                  <Icon aria-hidden="true" className="h-5 w-5 shrink-0 lg:mt-0.5" />
                  <span>
                    <span className="block text-xs font-semibold sm:text-sm lg:text-base">{title}</span>
                    <span className="mt-1 hidden leading-relaxed text-gray-600 dark:text-gray-300 lg:block">
                      {description}
                    </span>
                  </span>
                </button>
              );
            })}
          </div>
          <p className="mt-4 leading-relaxed text-gray-600 dark:text-gray-300 lg:hidden">{activePart.description}</p>
        </div>

        <div className="lg:col-span-6">
          <div className="flex h-[28rem] flex-col overflow-hidden rounded-xl border border-gray-200 bg-white dark:border-gray-700 dark:bg-gray-800">
            <div className="mx-4 flex shrink-0 items-baseline justify-between gap-4 border-b border-gray-200 py-4 dark:border-gray-700 sm:mx-6">
              <span className="font-semibold">{activePart.title}</span>
              <span className="text-sm tabular-nums text-gray-600 dark:text-gray-300">
                {clock(now)}, {doneCount} of {tasks.length} done
              </span>
            </div>
            {/* The panels lie on top of each other, and each one scrolls by itself. */}
            <div className="relative flex-1">
              {PLANNER_PARTS.map(({ id }) => (
                <div
                  key={id}
                  role="tabpanel"
                  id={`panel-${id}`}
                  aria-labelledby={`tab-${id}`}
                  className={`absolute inset-0 transition-opacity duration-200 motion-reduce:transition-none ${
                    id === active ? "opacity-100" : "invisible opacity-0"
                  }`}
                >
                  {panels[id]}
                </div>
              ))}
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
