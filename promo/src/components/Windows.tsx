import type {ReactNode} from 'react';
import {ArrowDownToLine, Check, ChevronLeft, ChevronRight, FileArchive, FileText, Folder, Image as ImageIcon, Link, Lock, Search, Video} from 'lucide-react';
import {GLASS_BLUR, ProgressTrack} from './Glass';
import {download} from '../content';
import {clamp01, color, white} from '../theme';

const TrafficLights = () => (
  <div className="flex items-center gap-[6px]">
    {['#ff5f57', '#febc2e', '#28c840'].map((dot) => (
      <div key={dot} style={{width: 11, height: 11, borderRadius: 6, background: dot}} />
    ))}
  </div>
);

export type FinderItemKind = 'image' | 'archive' | 'folder' | 'video' | 'text';

export type FinderItem = {name: string; tint: string; kind: FinderItemKind};

export const FINDER_ICONS = {
  image: ImageIcon,
  archive: FileArchive,
  folder: Folder,
  video: Video,
  text: FileText,
} as const;

const TILE = {width: 104, height: 100};

type FinderWindowProps = {
  x: number;
  y: number;
  width?: number;
  height?: number;
  items: readonly FinderItem[];
  path?: string;
  selected?: number;
  // 0–1，选中高亮的浓度
  selectGlow?: number;
  opacity?: number;
  scale?: number;
};

export const FinderWindow = ({
  x,
  y,
  width = 648,
  height = 402,
  items,
  path = 'Downloads',
  selected = 0,
  selectGlow = 1,
  opacity = 1,
  scale = 1,
}: FinderWindowProps) => {
  return (
    <div
      className="absolute flex flex-col overflow-hidden"
      style={{
        left: x,
        top: y,
        width,
        height,
        opacity: clamp01(opacity),
        transform: `scale(${scale})`,
        transformOrigin: 'center',
        borderRadius: 12,
        background: 'rgba(20,21,26,0.90)',
        backdropFilter: GLASS_BLUR,
        WebkitBackdropFilter: GLASS_BLUR,
        border: `1px solid ${white(0.14)}`,
        boxShadow: '0 34px 80px rgba(0,0,0,0.66)',
      }}
    >
      <div className="flex h-[30px] shrink-0 items-center px-3">
        <TrafficLights />
        <div className="flex-1 text-center text-[11px] font-medium text-label-3">{path}</div>
        <div style={{width: 45}} />
      </div>
      <div className="flex h-[34px] shrink-0 items-center gap-2 px-3" style={{background: white(0.03)}}>
        <ChevronLeft size={15} strokeWidth={2.4} color={color.secondary} />
        <ChevronRight size={15} strokeWidth={2.4} color={color.tertiary} />
        <div className="text-[11px] font-semibold text-label-2">{path}</div>
        <div className="flex-1" />
        <div className="flex h-[22px] w-[150px] items-center gap-[6px] rounded-full px-[9px]" style={{background: white(0.07)}}>
          <Search size={10} strokeWidth={2.4} color={color.tertiary} />
          <span className="text-[10px] text-label-3">Search</span>
        </div>
      </div>
      <div style={{height: 1, background: color.divider}} />
      <div className="relative flex min-h-0 flex-1 flex-wrap content-start gap-[6px]" style={{padding: 18}}>
        {items.map((item, index) => {
          const Icon = FINDER_ICONS[item.kind];
          const isSelected = index === selected;
          return (
            <div
              key={item.name}
              className="relative flex flex-col items-center gap-[6px] px-[6px] py-[8px]"
              style={{width: TILE.width, height: TILE.height}}
            >
              {isSelected ? (
                <div
                  className="absolute inset-0 rounded-[9px]"
                  style={{
                    background: 'rgba(10,132,255,0.16)',
                    border: '1px solid rgba(10,132,255,0.42)',
                    opacity: selectGlow,
                  }}
                />
              ) : null}
              <div className="relative flex h-[46px] items-center justify-center">
                <Icon size={40} strokeWidth={1.3} color={item.tint} />
              </div>
              <div
                className="relative text-center text-[10px] leading-[12px] font-medium"
                style={{
                  display: '-webkit-box',
                  WebkitLineClamp: 2,
                  WebkitBoxOrient: 'vertical',
                  overflow: 'hidden',
                  background: isSelected && selectGlow > 0.3 ? color.blue : 'transparent',
                  color: isSelected && selectGlow > 0.3 ? '#fff' : undefined,
                  borderRadius: 4,
                  padding: isSelected && selectGlow > 0.3 ? '1.5px 5px' : 0,
                }}
              >
                {item.name}
              </div>
            </div>
          );
        })}
      </div>
      <div className="flex h-[22px] shrink-0 items-center justify-center text-[10px] text-label-3">
        {items.length} items
      </div>
      <div className="h-2" />
    </div>
  );
};

type BrowserWindowProps = {
  x: number;
  y: number;
  width?: number;
  height?: number;
  // 0–1，下载进度，用来点亮地址栏右侧的下载按钮
  progress?: number;
  opacity?: number;
  scale?: number;
  children?: ReactNode;
};

export const BrowserWindow = ({x, y, width = 760, height = 470, progress = 0, opacity = 1, scale = 1, children}: BrowserWindowProps) => (
  <div
    className="absolute flex flex-col overflow-hidden"
    style={{
      left: x,
      top: y,
      width,
      height,
      opacity: clamp01(opacity),
      transform: `scale(${scale})`,
      transformOrigin: 'center',
      borderRadius: 12,
      background: '#13141a',
      border: `1px solid ${white(0.13)}`,
      boxShadow: '0 34px 80px rgba(0,0,0,0.66)',
    }}
  >
    <div className="flex h-[34px] shrink-0 items-end gap-[10px] px-3">
      <div className="pb-[11px]">
        <TrafficLights />
      </div>
      <div
        className="flex h-[26px] items-center gap-[7px] rounded-t-[8px] px-[11px] text-[10.5px] font-medium"
        style={{background: '#1d1f28', width: 196}}
      >
        <div style={{width: 9, height: 9, borderRadius: 3, background: color.blue}} />
        <span className="truncate text-label-2">Launch assets — Release</span>
      </div>
    </div>
    <div className="flex h-[38px] shrink-0 items-center gap-2 px-3" style={{background: 'rgba(10,11,15,0.72)'}}>
      <ChevronLeft size={14} strokeWidth={2.4} color={color.tertiary} />
      <div className="flex h-[24px] flex-1 items-center gap-[7px] rounded-full px-[11px]" style={{background: white(0.07)}}>
        <Lock size={10} strokeWidth={2.6} color={color.tertiary} />
        <span className="text-[10.5px] text-label-2">example.com/launch-assets</span>
        <div className="flex-1" />
        <Link size={11} strokeWidth={2.2} color={color.tertiary} />
      </div>
      <div className="relative flex items-center justify-center" style={{width: 24, height: 24}}>
        <ArrowDownToLine size={14} strokeWidth={2.3} color={progress > 0.01 ? color.blue : color.tertiary} />
        {progress > 0.01 ? (
          <div
            className="absolute -bottom-[2px] h-[2px] rounded-full"
            style={{width: 16 * clamp01(progress), background: color.blue}}
          />
        ) : null}
      </div>
    </div>
    <div className="relative min-h-0 flex-1" style={{background: 'radial-gradient(110% 85% at 50% 0%, #1c2234 0%, #0e1017 72%)'}}>
      <div className="absolute inset-x-0 top-[34px] flex flex-col items-center gap-[16px]">
        <div className="flex flex-col items-center gap-[6px]">
          <div className="rounded-full px-3 py-[3px] text-[9.5px] font-semibold tracking-wider uppercase" style={{background: 'rgba(10,132,255,0.16)', color: color.cyan, border: '1px solid rgba(100,210,255,0.22)'}}>
            Release Bundle · v2.4
          </div>
          <div className="text-[20px] font-semibold tracking-tight" style={{color: white(0.95)}}>Launch Assets Kit</div>
          <div className="text-[11.5px]" style={{color: color.secondary}}>Artwork, screenshots, and press notes in one archive</div>
        </div>
        <div
          className="flex items-center gap-[8px] rounded-full px-[18px] py-[8px] text-[11.5px] font-semibold"
          style={{background: color.blue, boxShadow: `0 10px 26px ${color.blue}55`}}
        >
          <ArrowDownToLine size={13} strokeWidth={2.6} color="#fff" />
          <span style={{color: '#fff'}}>Download launch-assets.zip</span>
        </div>
        <div className="flex gap-[14px] pt-1">
          {[
            {title: 'Hero Light.png', detail: '4K · Wallpaper', accent: '#ff9f68', bg: 'linear-gradient(145deg, rgba(255,159,104,0.22), rgba(20,24,36,0.75))'},
            {title: 'App Icons', detail: '1024px · PNG', accent: '#64d2ff', bg: 'linear-gradient(145deg, rgba(100,210,255,0.20), rgba(20,24,36,0.75))'},
            {title: 'Release Notes', detail: 'Markdown · EN/ZH', accent: '#8fe3c0', bg: 'linear-gradient(145deg, rgba(143,227,192,0.18), rgba(20,24,36,0.75))'},
          ].map((card) => (
            <div
              key={card.title}
              className="flex flex-col justify-between p-3"
              style={{
                width: 178,
                height: 112,
                borderRadius: 12,
                background: card.bg,
                border: `1px solid ${white(0.11)}`,
                boxShadow: '0 10px 24px rgba(0,0,0,0.32)',
              }}
            >
              <div className="flex items-center gap-2">
                <div style={{width: 8, height: 8, borderRadius: 4, background: card.accent}} />
                <span className="text-[11px] font-semibold" style={{color: white(0.92)}}>{card.title}</span>
              </div>
              <div className="text-[10px]" style={{color: color.secondary}}>{card.detail}</div>
            </div>
          ))}
        </div>
      </div>
    </div>
    {children}
  </div>
);

type DownloadPopoverProps = {
  x: number;
  y: number;
  progress: number;
  opacity?: number;
  done?: boolean;
};

export const DownloadPopover = ({x, y, progress, opacity = 1, done = false}: DownloadPopoverProps) => {
  const value = clamp01(progress);
  return (
    <div
      className="absolute flex flex-col gap-[9px] p-[12px]"
      style={{
        left: x,
        top: y,
        width: 336,
        borderRadius: 12,
        background: 'rgba(22,23,28,0.92)',
        backdropFilter: GLASS_BLUR,
        WebkitBackdropFilter: GLASS_BLUR,
        border: `1px solid ${white(0.14)}`,
        boxShadow: '0 22px 52px rgba(0,0,0,0.62)',
        opacity: clamp01(opacity),
      }}
    >
      <div className="flex items-center gap-[10px]">
        <div
          className="flex shrink-0 items-center justify-center"
          style={{width: 34, height: 34, borderRadius: 8, background: done ? `${color.green}22` : white(0.08)}}
        >
          {done ? <Check size={18} strokeWidth={2.8} color={color.green} /> : <FileArchive size={18} strokeWidth={2} color={color.secondary} />}
        </div>
        <div className="flex min-w-0 flex-1 flex-col gap-[3px]">
          <div className="truncate text-[12.5px] leading-[15px] font-semibold">{download.name}</div>
          <div className="tabular text-[10px] leading-[12px] text-label-2">
            {done ? `${download.size} · ${download.path}` : `${(48.2 * value).toFixed(1)} MB of ${download.size} · 12.4 MB/s`}
          </div>
        </div>
      </div>
      <div className="flex items-center gap-[9px]">
        <ProgressTrack value={value} tint={done ? color.green : color.blue} width={264} height={3} />
        <span className="tabular w-[34px] text-right font-mono text-[10px] font-semibold">{Math.round(value * 100)}%</span>
      </div>
    </div>
  );
};
