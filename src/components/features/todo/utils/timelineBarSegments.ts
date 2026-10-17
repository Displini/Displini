/**
 * Builds liquid-fill segments on the timeline bar, respecting task time state.
 * - Future: no liquid through the task block
 * - In-progress: liquid only up to the current-time position inside the block
 * - Overdue incomplete: no liquid (candy cone instead)
 * - Completed: no liquid (per-task completion bar instead)
 */

export type TaskTimeState = 'future' | 'in_progress' | 'overdue';

export type TimelineTaskBarSegment = {
  taskId: string;
  startPx: number;
  heightPx: number;
  startMin: number;
  endMin: number;
  timeState: TaskTimeState;
  isCompleted: boolean;
  isOverdue: boolean;
  completedAt?: string;
};

export type LiquidFillSegment = { top: number; height: number };

import { timeToMinutes } from './timeHelpers';

const DEFAULT_OPEN_ENDED_MINUTES = 30;

export function getTaskEndMinutes(startMin: number, endTime?: string | null): number {
  if (endTime) return timeToMinutes(endTime);
  return startMin + DEFAULT_OPEN_ENDED_MINUTES;
}

export function getTaskTimeState(
  startMin: number,
  endMin: number,
  currentMin: number,
): TaskTimeState {
  if (currentMin < startMin) return 'future';
  if (currentMin > endMin) return 'overdue';
  return 'in_progress';
}

/** True once the task's scheduled start time has been reached (wall-clock minutes). */
export function hasTaskStarted(startMin: number, currentMin: number): boolean {
  return currentMin >= startMin;
}

/** True once the task's scheduled end time has passed (wall-clock minutes). */
export function hasTaskEnded(endMin: number, currentMin: number): boolean {
  return currentMin > endMin;
}

/** Timeline bar fill only applies once the task's scheduled start has been reached */
export function isTimelineCompletionEligible(
  timeState: TaskTimeState,
  startMin: number,
  currentMin: number,
): boolean {
  return timeState !== 'future' && hasTaskStarted(startMin, currentMin);
}

export function getCompletedAtMinutes(completedAt: string): number {
  const d = new Date(completedAt);
  return d.getHours() * 60 + d.getMinutes();
}

/**
 * Show a completion fill on the bar only after the task window has ended and the
 * task was completed at or after its scheduled start (not while still in progress).
 */
export function shouldShowTimelineCompletionFill(
  startMin: number,
  endMin: number,
  currentMin: number,
  completedAt: string,
): boolean {
  if (!hasTaskStarted(startMin, currentMin)) return false;
  if (!hasTaskEnded(endMin, currentMin)) return false;
  return getCompletedAtMinutes(completedAt) >= startMin;
}

/**
 * Animate only when the user completes during/after the task window — never for
 * future tasks or when the clock later crosses into a pre-checked task.
 */
export function shouldAnimateTimelineCompletion(
  startMin: number,
  endMin: number,
  currentMin: number,
  completedAt: string,
): boolean {
  if (!hasTaskStarted(startMin, currentMin)) return false;
  if (getCompletedAtMinutes(completedAt) < startMin) return false;
  // Allow fill animation when marking done during the window (before end passes)
  if (!hasTaskEnded(endMin, currentMin)) {
    return getCompletedAtMinutes(completedAt) <= currentMin + 1;
  }
  return shouldShowTimelineCompletionFill(startMin, endMin, currentMin, completedAt) &&
    getCompletedAtMinutes(completedAt) <= currentMin + 1;
}

/** Subtract [cutStart, cutEnd) from a list of vertical segments */
function subtractRange(
  segments: LiquidFillSegment[],
  cutStart: number,
  cutEnd: number,
): LiquidFillSegment[] {
  if (cutEnd <= cutStart) return segments;
  const result: LiquidFillSegment[] = [];
  for (const seg of segments) {
    const segStart = seg.top;
    const segEnd = seg.top + seg.height;
    if (cutEnd <= segStart || cutStart >= segEnd) {
      result.push(seg);
      continue;
    }
    if (segStart < cutStart) {
      result.push({ top: segStart, height: cutStart - segStart });
    }
    if (segEnd > cutEnd) {
      result.push({ top: cutEnd, height: segEnd - cutEnd });
    }
  }
  return result.filter((s) => s.height > 0.5);
}

export function buildLiquidFillSegments(
  tasks: TimelineTaskBarSegment[],
  liquidTopPx: number,
  liquidBottomPx: number,
  currentMin: number,
): LiquidFillSegment[] {
  if (liquidBottomPx <= liquidTopPx) return [];

  let segments: LiquidFillSegment[] = [
    { top: liquidTopPx, height: liquidBottomPx - liquidTopPx },
  ];

  for (const task of tasks) {
    const { startPx, heightPx, startMin, endMin, timeState, isCompleted } = task;
    const blockEndPx = startPx + heightPx;

    if (blockEndPx <= liquidTopPx || startPx >= liquidBottomPx) continue;

    if (isCompleted && timeState !== 'future') {
      segments = subtractRange(segments, startPx, blockEndPx);
      continue;
    }

    if (timeState === 'future') {
      segments = subtractRange(segments, startPx, blockEndPx);
      continue;
    }

    if (timeState === 'overdue') {
      segments = subtractRange(segments, startPx, blockEndPx);
      continue;
    }

    if (timeState === 'in_progress') {
      const duration = Math.max(1, endMin - startMin);
      const frac = Math.min(1, Math.max(0, (currentMin - startMin) / duration));
      const nowPx = startPx + frac * heightPx;
      const cutStart = Math.max(startPx, nowPx);
      const cutEnd = blockEndPx;
      if (cutEnd > cutStart) {
        segments = subtractRange(segments, cutStart, cutEnd);
      }
    }
  }

  return segments;
}
