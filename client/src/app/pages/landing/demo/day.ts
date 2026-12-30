import { useEffect, useState } from "react";
import { colors } from "@/lib/designSystem";

/** Times are minutes after midnight. */
export interface DemoTask {
  id: string;
  emoji: string;
  color: string;
  title: string;
  start: number;
  end: number;
  isDone: boolean;
}

export interface DemoReminder {
  id: string;
  emoji: string;
  title: string;
  isDone: boolean;
}

export const WAKE_UP = 7 * 60;
export const BEDTIME = 23 * 60;

const { features, brand } = colors;

const DAY: Omit<DemoTask, "isDone">[] = [
  { id: "run", emoji: "🏃", color: features.medication, title: "Morning run", start: 480, end: 510 },
  { id: "plan", emoji: "📝", color: features.sport, title: "Project plan", start: 600, end: 690 },
  { id: "lunch", emoji: "🍽️", color: features.school, title: "Lunch with Sam", start: 750, end: 795 },
  { id: "dentist", emoji: "🦷", color: brand.primary, title: "Dentist", start: 900, end: 930 },
  { id: "groceries", emoji: "🛒", color: features.food, title: "Groceries", start: 1050, end: 1095 },
  { id: "read", emoji: "📖", color: features.journal, title: "Read a book", start: 1260, end: 1290 },
];

export const FIRST_REMINDERS: DemoReminder[] = [
  { id: "passport", emoji: "🛂", title: "Renew passport", isDone: false },
  { id: "gift", emoji: "🎁", title: "Buy a gift for Noor", isDone: false },
  { id: "bike", emoji: "🚲", title: "Fix the bike light", isDone: false },
];

/** The visitor's own clock. Late at night the example day would be empty, so then it shows an afternoon. */
function readClock() {
  const now = new Date();
  const minute = now.getHours() * 60 + now.getMinutes();
  return minute >= WAKE_UP + 30 && minute <= BEDTIME - 90 ? minute : 14 * 60 + 20;
}

export function useClock() {
  const [minute, setMinute] = useState(readClock);
  useEffect(() => {
    const timer = setInterval(() => setMinute(readClock()), 10_000);
    return () => clearInterval(timer);
  }, []);
  return minute;
}

/** Everything that is over is done, except the last one, so there is something to tick off. */
export function startDay(now: number): DemoTask[] {
  const past = DAY.filter((task) => task.end <= now);
  const missed = past[past.length - 1];
  return DAY.map((task) => ({ ...task, isDone: task.end <= now && task !== missed }));
}

export function clock(minute: number) {
  return `${String(Math.floor(minute / 60)).padStart(2, "0")}:${String(minute % 60).padStart(2, "0")}`;
}

export function duration(minutes: number) {
  const hours = Math.floor(minutes / 60);
  const rest = minutes % 60;
  return [hours && `${hours}h`, rest && `${rest}m`].filter(Boolean).join(" ");
}

/** Free time between the tasks that is still to come, from half an hour. */
export function freeTime(tasks: DemoTask[], now: number) {
  const slots: { start: number; end: number }[] = [];
  let from = Math.max(WAKE_UP, Math.ceil(now / 15) * 15);
  for (const task of [...tasks].sort((a, b) => a.start - b.start)) {
    if (task.start - from >= 30) slots.push({ start: from, end: task.start });
    from = Math.max(from, task.end);
  }
  if (BEDTIME - from >= 30) slots.push({ start: from, end: BEDTIME });
  return slots;
}
