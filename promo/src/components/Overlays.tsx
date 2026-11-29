import {CircleChevronDown, FileArchive, Image as ImageIcon, X} from 'lucide-react';
import {GLASS_BLUR} from './Glass';
import {IslandShoulders} from './Island';
import {NOTCH_WIDTH, STAGE, alpha, black, clamp01, color, white} from '../theme';
import {SHELF_LAYOUT, shelfMenuPlacement} from '../modules/shelfLayout';

const CENTER = STAGE.width / 2;

export const ShelfContextMenu = ({anchor, opacity, highlight}: {anchor: {x: number; y: number}; opacity: number; highlight: number}) => {
  const placement = shelfMenuPlacement(anchor, STAGE);
  return (
    <div
      role="menu"
      aria-label="Shelf file actions"
      className="absolute py-[5px] text-[12px] leading-[18px]"
      style={{
        left: placement.x,
        top: placement.y,
        width: SHELF_LAYOUT.menuWidth,
        background: 'rgba(22,23,28,0.92)',
        backdropFilter: GLASS_BLUR,
        WebkitBackdropFilter: GLASS_BLUR,
        border: `1px solid ${white(0.14)}`,
        borderRadius: 10,
        boxShadow: '0 16px 40px rgba(0,0,0,0.58)',
        opacity: clamp01(opacity),
        transform: `scale(${0.96 + 0.04 * clamp01(opacity)})`,
        transformOrigin: placement.transformOrigin,
      }}
    >
      {['Open', 'Show in Finder', 'Copy', 'Send to Quick Notes'].map((label, index) => (
        <div key={label} role="menuitem" className="mx-[4px] rounded-[5px] px-[8px] py-[3px]" style={{background: index === 1 && highlight > 0.5 ? color.blue : 'transparent'}}>
          {label}
        </div>
      ))}
      <div style={{height: 1, background: color.divider, margin: '4px 0'}} />
      <div role="menuitem" className="px-[12px] py-[3px]">Remove</div>
    </div>
  );
};

// Completed downloads and copy Quick Actions use the application's top-edge Dynamic Island bar.
const TOAST = {width: 560, height: 34};

type QuickActionToastProps = {
  title: string;
  detail: string;
  action: string;
  width?: number;
  opacity?: number;
  // Remaining lifetime shown along the bottom edge.
  countdown?: number;
  actionGlow?: number;
};

export const QuickActionToast = ({title, detail, action, width = TOAST.width, opacity = 1, countdown = 1, actionGlow = 0}: QuickActionToastProps) => {
  const sideWidth = (width - NOTCH_WIDTH) / 2;
  const visible = clamp01(opacity);
  const left = CENTER - width / 2;
  return (
  <>
    <IslandShoulders left={left} width={width} size={10} opacity={visible} />
    <div
      data-quick-action-bar
      className="absolute flex items-center overflow-hidden"
      style={{
        left,
        top: 0,
        width,
        height: TOAST.height,
        borderRadius: '0 0 18px 18px',
        background: '#000',
        border: `1px solid ${white(0.12)}`,
        borderTop: 'none',
        opacity: visible,
        transform: `translateY(${(1 - visible) * -TOAST.height}px)`,
        boxShadow: `0 16px 38px ${black(0.62 * visible)}`,
      }}
    >
      <div className="flex shrink-0 items-center gap-[9px] overflow-hidden" style={{width: sideWidth, padding: '0 8px 0 14px'}}>
        <div className="flex shrink-0 items-center justify-center rounded-[7px]" style={{width: 24, height: 24, background: white(0.08)}}>
          <FileArchive size={12} strokeWidth={2.2} color={white(0.84)} />
        </div>
        <div className="flex min-w-0 flex-1 flex-col gap-[1px]">
          <div className="truncate text-[11.5px] leading-[13.5px] font-medium" style={{color: white(0.95)}}>
            {title}
          </div>
          <div className="truncate text-[9.5px] leading-[11px]" style={{color: white(0.56)}}>
            {detail}
          </div>
        </div>
      </div>
      <div className="h-full shrink-0" style={{width: NOTCH_WIDTH}} />
      <div className="flex shrink-0 items-center justify-end gap-[7px]" style={{width: sideWidth, padding: '0 14px 0 8px'}}>
        <div
          data-quick-action-primary
          className="shrink-0 whitespace-nowrap rounded-full px-3 py-[5px] text-[11px] leading-[13px] font-medium"
          style={{
            background: actionGlow > 0.2 ? alpha(color.blue, 0.88) : white(0.14 + 0.1 * actionGlow),
            color: white(0.96),
            boxShadow: actionGlow > 0.2 ? `0 0 14px ${alpha(color.blue, 0.45)}` : undefined,
          }}
        >
          {action}
        </div>
        <div data-quick-action-more className="flex shrink-0 items-center justify-center" style={{width: 19, height: 24}}>
          <CircleChevronDown size={13} strokeWidth={2.4} color={white(0.92)} />
        </div>
        <div data-quick-action-dismiss className="flex shrink-0 items-center justify-center" style={{width: 20, height: 20}}>
          <X size={9} strokeWidth={3} color={white(0.45)} />
        </div>
      </div>
      <div className="absolute bottom-0" style={{left: 16, right: 16, height: 2, borderRadius: 1, background: white(0.10)}}>
        <div style={{width: `${clamp01(countdown) * 100}%`, height: 2, borderRadius: 1, background: `linear-gradient(to right, ${alpha(color.blue, 0.7)}, ${white(0.6)})`}} />
      </div>
    </div>
  </>
  );
};

type DragGhostProps = {
  x: number;
  y: number;
  name: string;
  tint: string;
  // Drag lift amount, normalized to 0–1.
  hold?: number;
  opacity?: number;
};

export const DragGhost = ({x, y, name, tint, hold = 0, opacity = 1}: DragGhostProps) => (
  <div
    className="absolute flex flex-col items-center gap-[6px]"
    style={{
      left: x,
      top: y,
      opacity: clamp01(opacity),
      transform: `translate(-50%, -50%) scale(${0.92 + 0.12 * hold}) rotate(${-3 + 3 * hold}deg)`,
    }}
  >
    <div
      className="relative flex items-center justify-center overflow-hidden"
      style={{
        width: 84,
        height: 68,
        borderRadius: 14,
        background: `radial-gradient(circle at 28% 26%, ${alpha(tint, 0.85)} 0%, transparent 58%), radial-gradient(circle at 76% 78%, rgba(124,96,255,0.65) 0%, transparent 62%), linear-gradient(145deg, #1b2234, #0d1019)`,
        border: `1px solid ${white(0.26)}`,
        boxShadow: `0 20px 44px rgba(0,0,0,0.62), 0 0 22px ${alpha(tint, 0.25)}`,
      }}
    >
      <div
        className="absolute rounded-full"
        style={{left: 14, top: 12, width: 22, height: 22, background: 'radial-gradient(circle, rgba(255,244,214,0.92), rgba(255,176,102,0))'}}
      />
      <div
        className="absolute inset-x-0 bottom-0"
        style={{height: 22, background: 'linear-gradient(to top, rgba(8,10,16,0.72), transparent)'}}
      />
      <ImageIcon size={22} strokeWidth={1.7} color={white(0.92)} style={{position: 'relative', zIndex: 1}} />
    </div>
    <div
      className="rounded-full px-[10px] py-[3px] text-[10px] font-medium"
      style={{
        background: 'rgba(14,16,22,0.82)',
        backdropFilter: GLASS_BLUR,
        WebkitBackdropFilter: GLASS_BLUR,
        border: `1px solid ${white(0.16)}`,
        boxShadow: '0 8px 20px rgba(0,0,0,0.45)',
      }}
    >
      {name}
    </div>
  </div>
);
