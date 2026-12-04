import {createContext, useContext} from 'react';
import type {FC} from 'react';
import {expoOut} from '../motion';
import {alpha, color} from '../theme';

export const CursorOpacityContext = createContext(1);

// The arrow tip is anchored at (x, y).
export const Cursor: FC<{x: number; y: number; pressed?: number; opacity?: number}> = ({
  x,
  y,
  pressed = 0,
  opacity = 1,
}) => {
  const sceneOpacity = useContext(CursorOpacityContext);
  return (
  <svg
    width={20}
    height={26}
    viewBox="0 0 20 26"
    className="absolute"
    style={{
      left: x - 2,
      top: y - 2,
      opacity: opacity * sceneOpacity,
      transform: `scale(${1 - pressed * 0.1})`,
      transformOrigin: '2px 2px',
      filter: 'drop-shadow(0 1px 1.5px rgba(0,0,0,0.45))',
    }}
  >
    <path
      d="M2 2 L2 20.4 L6.5 16.3 L9.5 23.5 L12.6 22.2 L9.7 15.2 L15.9 15.2 Z"
      fill="#000"
      stroke="#fff"
      strokeWidth={1.3}
      strokeLinejoin="round"
    />
  </svg>
  );
};

// Dual-ring tactile click feedback expanding from the pointer tip as progress moves from 0 to 1.
export const ClickRipple: FC<{x: number; y: number; progress: number}> = ({x, y, progress}) => {
  if (progress <= 0 || progress >= 1) {
    return null;
  }
  const eased = expoOut(progress);
  const outerSize = 10 + eased * 36;
  const innerProgress = Math.min(1, progress / 0.42);
  const innerSize = 6 + expoOut(innerProgress) * 14;
  return (
    <>
      <div
        data-click-ripple
        className="pointer-events-none absolute rounded-full"
        style={{
          left: x - outerSize / 2,
          top: y - outerSize / 2,
          width: outerSize,
          height: outerSize,
          border: '1.5px solid rgba(255,255,255,0.9)',
          boxShadow: `0 0 12px ${alpha(color.blue, 0.55 * (1 - progress))}`,
          opacity: (1 - progress) * 0.92,
        }}
      />
      {innerProgress < 1 ? (
        <div
          className="pointer-events-none absolute rounded-full"
          style={{
            left: x - innerSize / 2,
            top: y - innerSize / 2,
            width: innerSize,
            height: innerSize,
            background: alpha(color.blue, 0.36 * (1 - innerProgress)),
            border: '1px solid rgba(255,255,255,0.75)',
            opacity: 1 - innerProgress,
          }}
        />
      ) : null}
    </>
  );
};
