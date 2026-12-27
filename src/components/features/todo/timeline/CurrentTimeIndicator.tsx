import React, { useState, useEffect, useLayoutEffect, useRef, useMemo } from 'react';
import { flushSync } from 'react-dom';
import { Clock } from 'lucide-react';
import { calculatePosition, TimelineBounds } from '../utils/timelineCalculations';
import { formatTimeString, getCurrentTime } from '@/lib/timeUtils';
import { timeToMinutes, minutesToTime } from '../utils/timeHelpers';
import { TaskGroup } from '../utils/taskGrouping';
import {
  buildLiquidFillSegments,
  getTaskEndMinutes,
  getTaskTimeState,
  hasTaskStarted,
  shouldAnimateTimelineCompletion,
  shouldShowTimelineCompletionFill,
  type TimelineTaskBarSegment,
} from '../utils/timelineBarSegments';

const CANDY_CONE_STRIPE_SIZE = 6;
const CANDY_CONE_STRIPE_PATTERN = 12;
const CANDY_CONE_MIN_HEIGHT = 4;
const CANDY_CONE_OPACITY = 0.8;
const TIMELINE_BAR_CENTER_OFFSET = 4;
const BELOW_TIMELINE_OFFSET = 16;
const COMPLETION_FILL_ANIMATION_MS = 600;

function CompletionFillBar({
  playAnimation,
  fillColor,
  onFillComplete,
}: {
  playAnimation: boolean;
  fillColor: string;
  onFillComplete?: () => void;
}) {
  const barStyle: React.CSSProperties = {
    position: 'absolute',
    left: 0,
    top: 0,
    width: '100%',
    height: '100%',
    backgroundColor: fillColor,
  };

  if (playAnimation) {
    return (
      <div
        className="task-complete-fill-bar-animate"
        style={barStyle}
        onAnimationEnd={(e) => {
          if (e.currentTarget !== e.target) return;
          onFillComplete?.();
        }}
      />
    );
  }
  return <div className="task-complete-fill-bar-static" style={barStyle} />;
}

interface PositionedGroup {
  group: TaskGroup;
  topPx: number;
  heightPx: number;
}

interface CurrentTimeIndicatorProps {
  bounds: TimelineBounds;
  isToday: boolean;
  fillPercentage: number;
  lastTaskEndTime?: number;
  taskGroups?: TaskGroup[];
  positionedGroups?: PositionedGroup[];
  timelineHeight?: number;
  currentTime?: string;
  isPastDate?: boolean;
  startOffsetPercent?: number;
  visualStartPx?: number;
  visualEndPx?: number;
  currentPosPx?: number;
  pxPerMinute?: number;
  /** Hide clock pill when it would duplicate a task time label at the same position */
  suppressClockDisplay?: boolean;
}

export function CurrentTimeIndicator({
  bounds,
  isToday,
  fillPercentage,
  lastTaskEndTime,
  positionedGroups = [],
  timelineHeight = 0,
  currentTime: propCurrentTime,
  startOffsetPercent = 0,
  visualStartPx = 0,
  visualEndPx = 0,
  currentPosPx = 0,
  suppressClockDisplay = false,
}: CurrentTimeIndicatorProps) {
  const scheduledCompletionsRef = useRef<string>('');
  const lastCompletionSegmentsRef = useRef<
    Array<{ taskId: string; startPx: number; heightPx: number; completedAt: string }>
  >([]);
  const prevCompletionKeysRef = useRef<Set<string>>(new Set());
  const hasInitializedCompletionKeysRef = useRef(false);
  const [fillAnimateKeys, setFillAnimateKeys] = useState<Set<string>>(() => new Set());
  const [uncompleteSegmentsToShow, setUncompleteSegmentsToShow] = useState<
    Array<{ taskId: string; startPx: number; heightPx: number }>
  >([]);
  const prevLiquidStructureKeyRef = useRef<string | null>(null);
  const [suppressLiquidTransition, setSuppressLiquidTransition] = useState(false);

  const now = getCurrentTime();
  const currentTime = propCurrentTime || formatTimeString(now);
  const currentTimeMinutes = timeToMinutes(currentTime);
  const currentMinWithSec = now.getHours() * 60 + now.getMinutes() + now.getSeconds() / 60;

  const primaryColor =
    typeof window !== 'undefined'
      ? getComputedStyle(document.documentElement).getPropertyValue('--primary').trim()
      : '';
  const colorStyle = primaryColor ? `hsl(${primaryColor})` : 'hsl(var(--primary))';
  const baseFillColor = colorStyle;

  const taskBarSegments: TimelineTaskBarSegment[] = [];
  const completionSegments: Array<{
    taskId: string;
    startPx: number;
    heightPx: number;
    completedAt: string;
  }> = [];

  if (isToday && positionedGroups.length > 0 && timelineHeight > 0) {
    positionedGroups.forEach(({ group, topPx, heightPx }) => {
      const tasksCount = group.tasks?.length || 0;

      group.tasks?.forEach((t, taskIndex) => {
        if (!t.time) return;
        if (['medication', 'water', 'sleep'].includes(t.source || '')) return;

        const startMin = timeToMinutes(t.time);
        const endMin = getTaskEndMinutes(startMin, t.endTime);
        const timeState = getTaskTimeState(startMin, endMin, currentMinWithSec);
        const isOverdue = timeState === 'overdue';
        const isCompleted = Boolean(t.completed);

        let taskTopPx: number;
        let taskHeightPx: number;

        if (tasksCount === 1) {
          taskTopPx = topPx;
          taskHeightPx = heightPx;
        } else {
          const padding = 8;
          const gapSize = 8;
          const totalGaps = (tasksCount - 1) * gapSize;
          const availableHeight = heightPx - padding * 2 - totalGaps;
          const perTaskHeight = Math.max(CANDY_CONE_MIN_HEIGHT, availableHeight / tasksCount);
          taskTopPx = topPx + padding + taskIndex * (perTaskHeight + gapSize);
          taskHeightPx = perTaskHeight;
        }

        if (taskHeightPx <= 0 || taskTopPx < 0) return;

        const completedAt = t.completedAt
          ? typeof t.completedAt === 'string'
            ? t.completedAt
            : t.completedAt.toISOString()
          : undefined;

        taskBarSegments.push({
          taskId: t.id,
          startPx: taskTopPx,
          heightPx: taskHeightPx,
          startMin,
          endMin,
          timeState,
          isCompleted,
          isOverdue,
          completedAt,
        });

      });
    });
  }

  const newlyCompletedKeys =
    hasInitializedCompletionKeysRef.current
      ? taskBarSegments
          .filter((t) => t.isCompleted && t.completedAt)
          .map((t) => `${t.taskId}-${t.completedAt}`)
          .filter((k) => !prevCompletionKeysRef.current.has(k))
          .filter((k) => {
            const task = taskBarSegments.find((t) => `${t.taskId}-${t.completedAt}` === k);
            if (!task?.completedAt) return false;
            return shouldAnimateTimelineCompletion(
              task.startMin,
              task.endMin,
              currentMinWithSec,
              task.completedAt,
            );
          })
      : [];

  completionSegments.length = 0;
  taskBarSegments.forEach((task) => {
    if (!task.isCompleted || !task.completedAt) return;
    const segKey = `${task.taskId}-${task.completedAt}`;
    const showStatic = shouldShowTimelineCompletionFill(
      task.startMin,
      task.endMin,
      currentMinWithSec,
      task.completedAt,
    );
    const showWhileAnimating =
      fillAnimateKeys.has(segKey) || newlyCompletedKeys.includes(segKey);
    if (!showStatic && !showWhileAnimating) return;
    completionSegments.push({
      taskId: task.taskId,
      startPx: task.startPx,
      heightPx: task.heightPx,
      completedAt: task.completedAt,
    });
  });

  const completionKeys = completionSegments
    .map((s) => `${s.taskId}-${s.completedAt}`)
    .sort()
    .join(',');

  const isAnimatableCompletionKey = (segKey: string) => {
    const task = taskBarSegments.find((t) => `${t.taskId}-${t.completedAt}` === segKey);
    if (!task?.completedAt) return false;
    if (!hasTaskStarted(task.startMin, currentMinWithSec)) return false;
    return shouldAnimateTimelineCompletion(
      task.startMin,
      task.endMin,
      currentMinWithSec,
      task.completedAt,
    );
  };

  const animatingKeys = useMemo(() => {
    const keys = new Set(fillAnimateKeys);
    newlyCompletedKeys.forEach((k) => keys.add(k));
    for (const key of keys) {
      const seg = completionSegments.find((s) => `${s.taskId}-${s.completedAt}` === key);
      const task = seg && taskBarSegments.find((t) => t.taskId === seg.taskId);
      if (!task || !hasTaskStarted(task.startMin, currentMinWithSec)) {
        keys.delete(key);
      }
    }
    return keys;
  }, [
    fillAnimateKeys,
    newlyCompletedKeys.join(','),
    taskBarSegments,
    completionSegments,
    currentMinWithSec,
  ]);

  const allCompletedKeys = useMemo(
    () =>
      new Set(
        taskBarSegments
          .filter((t) => t.isCompleted && t.completedAt)
          .map((t) => `${t.taskId}-${t.completedAt}`),
      ),
    [taskBarSegments],
  );

  useLayoutEffect(() => {
    const currentKeySet = allCompletedKeys;
    const prevKeySet = prevCompletionKeysRef.current;
    const hasKeyOverlap = [...currentKeySet].some((k) => prevKeySet.has(k));
    const isDateSwitch =
      hasInitializedCompletionKeysRef.current &&
      !hasKeyOverlap &&
      prevKeySet.size > 0 &&
      currentKeySet.size > 0;

    if (!hasInitializedCompletionKeysRef.current) {
      prevCompletionKeysRef.current = currentKeySet;
      hasInitializedCompletionKeysRef.current = true;
      return;
    }

    if (isDateSwitch) {
      prevCompletionKeysRef.current = currentKeySet;
      setFillAnimateKeys(new Set());
      return;
    }

    const added: string[] = [];
    for (const key of currentKeySet) {
      if (!prevKeySet.has(key)) added.push(key);
    }
    prevCompletionKeysRef.current = currentKeySet;

    const addedAnimatable = added.filter(isAnimatableCompletionKey);
    if (addedAnimatable.length === 0) return;

    flushSync(() => {
      setFillAnimateKeys((prev) => {
        const next = new Set(prev);
        addedAnimatable.forEach((k) => next.add(k));
        return next;
      });
    });
  }, [completionKeys, completionSegments.length, allCompletedKeys]);

  useEffect(() => {
    if (completionSegments.length === 0) return;
    if (completionKeys === scheduledCompletionsRef.current) return;
    scheduledCompletionsRef.current = completionKeys;
  }, [completionKeys, completionSegments.length, allCompletedKeys]);

  useEffect(() => {
    const prev = lastCompletionSegmentsRef.current;
    const currentIds = new Set(completionSegments.map((s) => s.taskId));
    const uncomplete = prev.filter((p) => !currentIds.has(p.taskId));
    if (uncomplete.length > 0) {
      setFillAnimateKeys((prev) => {
        const next = new Set(prev);
        uncomplete.forEach(({ taskId, completedAt }) => {
          next.delete(`${taskId}-${completedAt}`);
        });
        return next;
      });
      setUncompleteSegmentsToShow((prevSegs) => [
        ...prevSegs.filter((s) => !uncomplete.some((u) => u.taskId === s.taskId)),
        ...uncomplete.map(({ taskId, startPx, heightPx }) => ({ taskId, startPx, heightPx })),
      ]);
      const id = setTimeout(() => {
        setUncompleteSegmentsToShow((prevSegs) =>
          prevSegs.filter((s) => !uncomplete.some((u) => u.taskId === s.taskId)),
        );
      }, COMPLETION_FILL_ANIMATION_MS);
      lastCompletionSegmentsRef.current = completionSegments.map((s) => ({ ...s }));
      return () => clearTimeout(id);
    }
    lastCompletionSegmentsRef.current = completionSegments.map((s) => ({ ...s }));
  }, [completionKeys, completionSegments.length, allCompletedKeys]);

  let position: number;
  let showBelowTimeline = false;

  if (timelineHeight > 0) {
    position = (Math.max(0, currentPosPx) / timelineHeight) * 100;
    if (lastTaskEndTime !== undefined && currentTimeMinutes > lastTaskEndTime) {
      showBelowTimeline = true;
      position = visualEndPx > 0 ? (visualEndPx / timelineHeight) * 100 : 100;
    } else {
      position = Math.min(100, Math.max(0, position));
    }
  } else {
    const endPositionPercent =
      lastTaskEndTime !== undefined
        ? Math.min(100, calculatePosition(minutesToTime(lastTaskEndTime), bounds))
        : 100;

    if (bounds.rangeMinutes === 0) {
      position = 0;
    } else if (lastTaskEndTime !== undefined && currentTimeMinutes > lastTaskEndTime) {
      showBelowTimeline = true;
      position = endPositionPercent;
    } else {
      position = Math.min(100, calculatePosition(currentTime, bounds));
    }
  }

  let liquidTopPx = 0;
  let liquidBottomPx = 0;

  if (timelineHeight > 0 && currentPosPx >= 0) {
    liquidTopPx = Math.max(0, visualStartPx);
    const capEnd = visualEndPx > 0 ? visualEndPx : timelineHeight;
    liquidBottomPx = Math.max(liquidTopPx, Math.min(Math.max(0, currentPosPx), capEnd));
  } else {
    const maxFillPercent =
      lastTaskEndTime !== undefined && visualEndPx > 0
        ? (visualEndPx / timelineHeight) * 100
        : 100;
    const validFillPercentage = Math.max(0, Math.min(maxFillPercent, fillPercentage));
    const offset = Math.max(0, Math.min(100, startOffsetPercent));
    const adjustedHeight = Math.max(0, validFillPercentage - offset);
    liquidTopPx = (offset / 100) * timelineHeight;
    liquidBottomPx = liquidTopPx + (adjustedHeight / 100) * timelineHeight;
  }

  const liquidStructureKey = `${taskBarSegments.map((t) => `${t.taskId}:${t.timeState}:${t.isCompleted}`).join('|')}|${completionKeys}|${Math.round(liquidBottomPx)}`;

  const liquidGaps = useMemo(
    () =>
      buildLiquidFillSegments(
        taskBarSegments,
        liquidTopPx,
        liquidBottomPx,
        currentMinWithSec,
      ),
    [taskBarSegments, liquidTopPx, liquidBottomPx, currentMinWithSec],
  );

  useEffect(() => {
    if (prevLiquidStructureKeyRef.current === null) {
      prevLiquidStructureKeyRef.current = liquidStructureKey;
      return;
    }
    if (liquidStructureKey === prevLiquidStructureKeyRef.current) return;
    prevLiquidStructureKeyRef.current = liquidStructureKey;
    setSuppressLiquidTransition(true);
    const id = requestAnimationFrame(() => {
      requestAnimationFrame(() => setSuppressLiquidTransition(false));
    });
    return () => cancelAnimationFrame(id);
  }, [liquidStructureKey]);

  const liquidFillClass = suppressLiquidTransition
    ? 'liquid-fill-bar liquid-fill-bar--instant'
    : 'liquid-fill-bar';

  const shouldShowCandy = (task: TimelineTaskBarSegment) => {
    if (!hasTaskStarted(task.startMin, currentMinWithSec)) return false;
    if (!task.isCompleted) {
      return task.isOverdue;
    }
    if (!task.completedAt) return false;
    const segKey = `${task.taskId}-${task.completedAt}`;
    return animatingKeys.has(segKey);
  };

  if (!isToday) return null;

  return (
    <>
      {liquidGaps.map((gap, i) => (
        <div
          key={`liquid-${i}-${gap.top}`}
          className={`absolute left-0 w-2 pointer-events-none ${liquidFillClass}`}
          style={{
            top: `${gap.top}px`,
            height: `${gap.height}px`,
            backgroundColor: baseFillColor,
            zIndex: 0,
          }}
        />
      ))}

      {taskBarSegments.filter(shouldShowCandy).map((task) => (
        <div
          key={`candy-${task.taskId}`}
          className="absolute left-0 w-2 pointer-events-none"
          style={{
            top: `${task.startPx}px`,
            height: `${task.heightPx}px`,
            background: `repeating-linear-gradient(
              45deg,
              hsl(var(--primary)) 0px,
              hsl(var(--primary)) ${CANDY_CONE_STRIPE_SIZE}px,
              hsl(var(--primary) / 0.22) ${CANDY_CONE_STRIPE_SIZE}px,
              hsl(var(--primary) / 0.22) ${CANDY_CONE_STRIPE_PATTERN}px
            )`,
            backgroundAttachment: 'local',
            opacity: CANDY_CONE_OPACITY,
            zIndex: 2,
            minHeight: `${CANDY_CONE_MIN_HEIGHT}px`,
          }}
        />
      ))}

      {completionSegments.map((seg) => {
        const segKey = `${seg.taskId}-${seg.completedAt}`;
        const isAnimating = animatingKeys.has(segKey);

        return (
          <div
            key={segKey}
            className="absolute left-0 w-2 overflow-hidden pointer-events-none"
            style={{
              top: `${seg.startPx}px`,
              height: `${seg.heightPx}px`,
              zIndex: 3,
            }}
          >
            <CompletionFillBar
              key={isAnimating ? `${segKey}-anim` : `${segKey}-static`}
              playAnimation={isAnimating}
              fillColor={baseFillColor}
              onFillComplete={() => {
                setFillAnimateKeys((prev) => {
                  if (!prev.has(segKey)) return prev;
                  const next = new Set(prev);
                  next.delete(segKey);
                  return next;
                });
              }}
            />
          </div>
        );
      })}

      {uncompleteSegmentsToShow.map((seg) => (
        <div
          key={`uncomplete-${seg.taskId}`}
          className="absolute left-0 w-2 overflow-hidden pointer-events-none"
          style={{
            top: `${seg.startPx}px`,
            height: `${seg.heightPx}px`,
            zIndex: 5,
          }}
        >
          <div
            className="task-complete-fill-bar-reverse"
            style={{
              position: 'absolute',
              left: 0,
              top: 0,
              width: '100%',
              height: '100%',
              backgroundColor: baseFillColor,
            }}
          />
        </div>
      ))}

      {showBelowTimeline || suppressClockDisplay ? null : (
        <div
          className="absolute flex items-center z-40"
          style={{
            left: `${TIMELINE_BAR_CENTER_OFFSET}px`,
            top: `${position}%`,
            transform: 'translate(-50%, -50%)',
          }}
        >
          <div
            className="w-2 h-6 rounded-full flex-shrink-0"
            style={{ backgroundColor: colorStyle }}
          />
          <div
            className="absolute text-[13px] font-semibold whitespace-nowrap flex items-center gap-1 rounded-full px-2 py-0.5 right-full mr-1"
            style={{
              color: colorStyle,
              pointerEvents: 'none',
              backgroundColor: 'hsl(var(--background))',
            }}
          >
            <Clock className="w-3 h-3 flex-shrink-0" />
            <span>{currentTime}</span>
          </div>
        </div>
      )}

      {showBelowTimeline && (
        <div
          className="absolute flex flex-col items-center z-30 rounded-full px-2 py-1"
          style={{
            left: `${TIMELINE_BAR_CENTER_OFFSET}px`,
            top:
              timelineHeight > 0 && visualEndPx > 0
                ? `${visualEndPx + BELOW_TIMELINE_OFFSET}px`
                : `${Math.min(100, (lastTaskEndTime !== undefined ? calculatePosition(minutesToTime(lastTaskEndTime), bounds) : 100) + 4)}%`,
            transform: 'translateX(-50%)',
            backgroundColor: 'hsl(var(--background))',
          }}
        >
          <div
            className="text-xs font-semibold whitespace-nowrap flex items-center gap-1"
            style={{ color: colorStyle, pointerEvents: 'none' }}
          >
            <Clock className="w-3 h-3" />
            <span>{currentTime}</span>
          </div>
        </div>
      )}
    </>
  );
}
