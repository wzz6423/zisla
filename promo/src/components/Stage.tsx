import type {FC, ReactNode} from 'react';
import {AbsoluteFill, useVideoConfig} from 'remotion';
import {STAGE} from '../theme';

// 1280×720 pt logical stage scaled proportionally to output dimensions (1.5× for 1080p, 3× for 4K).
export const Stage: FC<{children: ReactNode; opacity?: number}> = ({children, opacity = 1}) => {
  const {width} = useVideoConfig();
  return (
    <AbsoluteFill style={{backgroundColor: '#000', opacity}}>
      <div
        className="relative overflow-hidden font-sans text-label"
        style={{
          width: STAGE.width,
          height: STAGE.height,
          transform: `scale(${width / STAGE.width})`,
          transformOrigin: '0 0',
        }}
      >
        {children}
      </div>
    </AbsoluteFill>
  );
};

// Centers (x, y) while clamping translation so push-ins never expose off-stage edges.
export const Camera: FC<{scale: number; x: number; y: number; children: ReactNode}> = ({scale, x, y, children}) => {
  const translateX = Math.min(0, Math.max(STAGE.width * (1 - scale), STAGE.width / 2 - x * scale));
  const translateY = Math.min(0, Math.max(STAGE.height * (1 - scale), STAGE.height / 2 - y * scale));
  return (
    <div
      data-camera-scale={scale}
      className="absolute left-0 top-0"
      style={{
        width: STAGE.width,
        height: STAGE.height,
        transform: `translate(${translateX}px, ${translateY}px) scale(${scale})`,
        transformOrigin: '0 0',
      }}
    >
      {children}
    </div>
  );
};
