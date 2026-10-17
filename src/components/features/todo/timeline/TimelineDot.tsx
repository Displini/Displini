import React from 'react';
import { Clock } from 'lucide-react';
import { MissedAlertBadge } from './MissedAlertBadge';

interface TimelineDotProps {
  time: string;
  position: number;
  type: 'wake' | 'sleep' | 'water' | 'medication' | 'journal' | 'start' | 'end';
  isCompleted?: boolean;
  hasPassed?: boolean;
  isMissed?: boolean;
  onClick?: () => void;
  emoji?: string;
  showLabel?: boolean;
  labelPlacement?: 'left' | 'right';
  sizePx?: number;
  /** Same minute as current time at this position — show highlighted “now” label instead of duplicate clock */
  isCurrentTimeSlot?: boolean;
  /** Optional label above the time (e.g. Wake up / Sleeping time) */
  caption?: string;
}

const DOT_SIZE = 24; // Reduced to 24px for better proportion

export function TimelineDot({
  time,
  position,
  type,
  isCompleted = false,
  hasPassed = false,
  isMissed = false,
  onClick,
  emoji,
  showLabel = true,
  labelPlacement = 'right',
  sizePx = DOT_SIZE,
  isCurrentTimeSlot = false,
  caption,
}: TimelineDotProps) {
  const getDotColor = () => {
    if (isCurrentTimeSlot || isCompleted || hasPassed) {
      return 'hsl(var(--primary))';
    }
    return 'hsl(var(--muted))';
  };
  
  const dotColor = getDotColor();
  
  return (
    <div
      className="absolute flex items-center z-40"
      style={{
        left: '4px', // Center of 8px timeline bar (w-2 = 8px, center = 4px)
        top: `${position}%`,
        transform: 'translate(-50%, -50%)', // Center both horizontally and vertically
      }}
    >
      <button
        onClick={onClick}
        className="rounded-full flex items-center justify-center flex-shrink-0 relative"
        style={{
          width: `${sizePx}px`,
          height: `${sizePx}px`,
          backgroundColor: dotColor,
          border: 'none',
        }}
        aria-label={`${type} at ${time}`}
      >
        {emoji && (
          <span className="text-xs">{emoji}</span>
        )}
        
        {/* Missed alert badge */}
        {isMissed && (
          <MissedAlertBadge isMissed={true} size="sm" />
        )}
      </button>
      
      {/* Time label - positioned to the right of the dot */}
      {showLabel && (
        <div
          className={`absolute z-50 ${
            labelPlacement === 'right' ? 'left-7' : 'right-full mr-1.5 text-right'
          }`}
          style={{
            top: '50%',
            transform: 'translateY(-50%)',
            pointerEvents: 'none',
          }}
        >
          {caption && (
            <div className="text-[11px] font-medium text-foreground leading-tight mb-0.5 whitespace-nowrap">
              {caption}
            </div>
          )}
          <div
            className={`flex items-center gap-1 rounded-full px-2 py-0.5 whitespace-nowrap ${
              isCurrentTimeSlot
                ? 'text-[13px] font-semibold text-primary bg-background'
                : 'text-[13px] font-medium text-foreground'
            }`}
          >
            {isCurrentTimeSlot && <Clock className="w-3 h-3 shrink-0" />}
            <span>{time}</span>
          </div>
        </div>
      )}
    </div>
  );
}

