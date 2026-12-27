import { timeToMinutes } from './timeHelpers';

export type CoincidentTimeSlot = {
  time: string;
  topPx: number;
};

const DEFAULT_OVERLAP_THRESHOLD_PX = 16;

/** True when label time and current time share the same minute and Y position on the timeline */
export function isTimelineTimeOverlappingCurrent(
  labelTime: string,
  labelTopPx: number,
  currentTimeStr: string,
  currentPosPx: number,
  thresholdPx = DEFAULT_OVERLAP_THRESHOLD_PX,
): boolean {
  if (timeToMinutes(labelTime) !== timeToMinutes(currentTimeStr)) return false;
  return Math.abs(labelTopPx - currentPosPx) <= thresholdPx;
}

export function findCoincidentTimeSlots(
  entries: Array<{ time: string; topPx: number }>,
  currentTimeStr: string,
  currentPosPx: number,
  thresholdPx = DEFAULT_OVERLAP_THRESHOLD_PX,
): CoincidentTimeSlot[] {
  const curMin = timeToMinutes(currentTimeStr);
  const seen = new Set<string>();
  const slots: CoincidentTimeSlot[] = [];

  for (const { time, topPx } of entries) {
    const key = `${time}-${Math.round(topPx)}`;
    if (seen.has(key)) continue;
    if (timeToMinutes(time) !== curMin) continue;
    if (Math.abs(topPx - currentPosPx) > thresholdPx) continue;
    seen.add(key);
    slots.push({ time, topPx });
  }

  return slots;
}
