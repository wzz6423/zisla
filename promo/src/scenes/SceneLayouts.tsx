import {Check, ChevronDown, Grip, Image as ImageIcon, PawPrint} from 'lucide-react';
import {Img, useCurrentFrame, useVideoConfig} from 'remotion';
import {Caption, ChapterBeat, Headline} from '../components/Caption';
import {ClickRipple, Cursor} from '../components/Cursor';
import {MenuBar, Notch, Wallpaper} from '../components/Desktop';
import {GLASS_BLUR, GlassPanel, Hairline} from '../components/Glass';
import {Island} from '../components/Island';
import {ProviderLogo} from '../components/IslandChrome';
import {FilmMotion, ZislaMotion, easeOutAt, fadeWindow, linear, springAt} from '../motion';
import {alpha, black, clamp01, color, white} from '../theme';
import {LAYOUTS_DURATION, LAYOUT_ACTIONS, LAYOUT_SETTINGS, PLACEMENT_CONFIRM, layoutPets, layoutStateAt, petMotionAt} from './layoutsState';
import type {LayoutState} from './layoutsState';

export const LayoutPet = ({pet, frame, fps, size}: {pet: typeof layoutPets[keyof typeof layoutPets]; frame: number; fps: number; size: number}) => {
  const motion = petMotionAt(frame, fps);
  return (
    <Img
      src={pet.src}
      data-pet-id={pet.id}
      data-pet-frame={0}
      style={{width: size * pet.width / pet.height, height: size, objectFit: 'contain', imageRendering: 'pixelated', transform: `translateY(${motion.lift * size}px) scale(${motion.scale})`}}
    />
  );
};

const FloatingPill = ({state, fps}: {state: LayoutState; fps: number}) => {
  const vertical = state.placement.edge === 'left' || state.placement.edge === 'right';
  const camera = state.placement.mode === 'camera';
  const enter = clamp01(springAt(state.local, fps, LAYOUT_ACTIONS.pill, ZislaMotion.notice, 18));
  const settle = !state.editing && state.placement.mode === 'custom'
    ? clamp01(springAt(state.local, fps, LAYOUT_ACTIONS.confirmed, ZislaMotion.surfaceResize, 18))
    : 1;
  return (
    <div
      className="absolute"
      data-feature={camera ? 'island.camera' : `island.custom.${state.placement.edge}`}
      data-layout-style="pill"
      data-placement={state.placement.mode}
      data-placement-stage={state.editing ? 'preview' : 'committed'}
      data-edge={state.placement.edge}
      style={{
        left: state.rect.x,
        top: state.rect.y,
        width: state.rect.width,
        height: state.rect.height,
        transform: `scale(${0.92 + 0.08 * Math.min(enter, settle)})`,
      }}
    >
      <GlassPanel
        radius={9999}
        tint="#000"
        opacity={enter}
        className="flex items-center"
        style={{
          inset: 0,
          justifyContent: camera ? 'space-between' : 'center',
          flexDirection: vertical ? 'column' : 'row',
          gap: state.editing ? 0 : 6,
          padding: state.editing ? 0 : camera ? '0 12px' : vertical ? '10px 4px' : '4px 12px',
          border: 'none',
          boxShadow: state.editing
            ? `inset 0 0 0 2px ${color.blue}, 0 0 22px ${alpha(color.blue, 0.52)}, 0 10px 26px rgba(0,0,0,0.68)`
            : `inset 0 0 0 1px ${white(0.16)}, 0 10px 28px rgba(0,0,0,0.58)`,
        }}
      >
        {state.editing ? (
          <div className="flex items-center justify-center gap-[3px]">
            {[0, 1, 2].map((dot) => <span key={dot} className="rounded-full" style={{width: 3, height: 3, background: white(0.88)}} />)}
          </div>
        ) : (
          <>
            <ProviderLogo provider="claude" size={22} />
            <span className="font-rounded tabular text-[11px] font-semibold" data-active-tasks={3}>3</span>
          </>
        )}
      </GlassPanel>
    </div>
  );
};

const SelectControl = ({value, choices, open, selected, openProgress = 1}: {value: string; choices: readonly string[]; open: boolean; selected: number; openProgress?: number}) => (
  <div className="relative shrink-0" style={{width: 158}}>
    <div className="flex h-[26px] items-center justify-between gap-2 rounded-[6px] px-2 text-[11px] font-medium" style={{background: color.fillControl, border: `1px solid ${white(0.1)}`}}>
      <span className="truncate">{value}</span>
      <ChevronDown size={12} className="shrink-0 text-label-2" />
    </div>
    {open ? (
      <GlassPanel
        radius={8}
        tint="rgba(26,27,32,0.96)"
        opacity={openProgress}
        style={{left: 0, top: 34, width: 188, zIndex: 3, padding: 4, transform: `scale(${0.96 + 0.04 * openProgress})`, transformOrigin: 'top center'}}
      >
        {choices.map((choice, index) => (
          <div key={choice} className="flex h-[34px] items-center gap-[6px] rounded-[5px] px-[6px] text-[11px] font-medium" style={{background: index === selected ? alpha(color.blue, 0.18) : 'transparent'}}>
            <Check size={11} style={{opacity: index === selected ? 1 : 0, color: color.blue}} />
            {choice}
          </div>
        ))}
      </GlassPanel>
    ) : null}
  </div>
);

const menuOpenStart = (menu: LayoutState['menu']): number =>
  menu === 'style' ? 82 : menu === 'position' ? 196 : menu === 'pet' ? 656 : menu === 'side' ? 710 : 0;

const SettingsWindow = ({state, frame, fps}: {state: LayoutState; frame: number; fps: number}) => {
  const menuProgress = state.menu ? easeOutAt(state.local, [menuOpenStart(state.menu), menuOpenStart(state.menu) + 8], [0, 1]) : 0;
  const pageIn = state.pets ? easeOutAt(state.local, [LAYOUT_ACTIONS.pets, LAYOUT_ACTIONS.pets + 12], [0, 1]) : 1;
  const returnIn = state.placement.mode === 'custom' && !state.editing
    ? easeOutAt(state.local, [LAYOUT_ACTIONS.confirmed, LAYOUT_ACTIONS.confirmed + 12], [0, 1])
    : 1;
  return (
    <GlassPanel
      radius={14}
      tint="rgba(24,26,34,0.94)"
      opacity={returnIn}
      style={{left: LAYOUT_SETTINGS.x, top: LAYOUT_SETTINGS.y - 34, width: LAYOUT_SETTINGS.width, padding: 0, overflow: 'visible', boxShadow: '0 34px 86px rgba(0,0,0,0.62)', transform: `scale(${0.98 + 0.02 * returnIn})`}}
    >
      {/* Authentic macOS Settings window titlebar with traffic lights */}
      <div className="flex h-[34px] items-center px-[14px]" style={{borderBottom: `1px solid ${white(0.08)}`, background: white(0.03), borderRadius: '14px 14px 0 0'}}>
        <div className="flex items-center gap-[7px]">
          {['#ff5f57', '#febc2e', '#28c840'].map((dot) => <span key={dot} style={{width: 11, height: 11, borderRadius: 6, background: dot}} />)}
        </div>
        <div className="flex-1 text-center text-[12px] font-semibold" style={{color: white(0.84)}}>zisla Settings</div>
        <div style={{width: 47}} />
      </div>
      <div style={{padding: 20, opacity: pageIn, transform: `translateY(${(1 - pageIn) * 6}px)`}}>
        <div className="mb-3 flex h-[24px] items-center gap-[9px] text-[16px] font-semibold">
          {state.pets ? <PawPrint size={18} color={color.cyan} /> : <Grip size={18} color={color.blue} />}
          <span>{state.pets ? 'Pets' : 'Island style'}</span>
          <span className="ml-auto rounded-full px-2 py-[2px] text-[10px] font-medium" style={{background: white(0.07), color: color.secondary}}>{state.pets ? 'Appearance' : 'Layout'}</span>
        </div>
        {state.pets ? (
          <>
            <div className="flex h-[40px] items-center justify-between text-[12px]">
              <span>Current pet</span>
              <SelectControl value={state.petName} choices={['Bear', 'Chick']} selected={state.pet.id === 'bear' ? 0 : 1} open={state.menu === 'pet'} openProgress={menuProgress} />
            </div>
            <Hairline />
            <div className="flex h-[40px] items-center justify-between text-[12px]">
              <span>Import pet</span>
              <div className="flex h-[26px] w-[158px] items-center justify-center rounded-[6px] text-[11px] font-medium" style={{background: color.fillControl}}>Choose file</div>
            </div>
            <Hairline />
            <div className="flex h-[40px] items-center justify-between text-[12px]">
              <span>Side of the island</span>
              <SelectControl value={state.petSide === 'left' ? 'Left' : 'Right'} choices={['Left', 'Right']} selected={state.petSide === 'left' ? 0 : 1} open={state.menu === 'side'} openProgress={menuProgress} />
            </div>
            <Hairline />
            <div className="mt-4 flex items-center gap-4">
              <div className="flex h-[72px] w-[90px] items-center justify-center rounded-[10px]" style={{background: color.fillControl}}>
                <LayoutPet pet={state.pet} frame={frame} fps={fps} size={56} />
              </div>
              <div className="flex flex-col gap-[4px]">
                <span className="text-[15px] font-semibold">{state.petName}</span>
                <span className="text-[11px] text-label-2">Images and videos · up to 30 seconds</span>
              </div>
            </div>
          </>
        ) : (
          <>
            <div className="flex h-[40px] items-center justify-between text-[12px]">
              <span>Island style</span>
              <SelectControl value={state.style === 'notch' ? 'Notch mode' : 'Dynamic Island mode'} choices={['Notch mode', 'Dynamic Island mode']} selected={state.style === 'notch' ? 0 : 1} open={state.menu === 'style'} openProgress={menuProgress} />
            </div>
            {state.style === 'pill' ? (
              <>
                <Hairline />
                <div className="flex h-[40px] items-center justify-between text-[12px]">
                  <span>Island position</span>
                  <SelectControl value={state.placement.mode === 'camera' ? 'Camera position' : 'Custom position'} choices={['Camera position', 'Custom position']} selected={state.placement.mode === 'camera' ? 0 : 1} open={state.menu === 'position'} openProgress={menuProgress} />
                </div>
                {state.placement.mode === 'custom' ? (
                  <>
                    <Hairline />
                    <div className="flex h-[40px] items-center justify-between text-[12px]">
                      <span>{state.placement.edge.charAt(0).toUpperCase() + state.placement.edge.slice(1)} edge</span>
                      <div className="flex h-[26px] w-[158px] items-center justify-center rounded-[6px] text-[11px] font-medium" style={{background: color.fillControl}}>Adjust position</div>
                    </div>
                  </>
                ) : null}
              </>
            ) : null}
          </>
        )}
      </div>
    </GlassPanel>
  );
};

const EdgeSnapRail = ({edge, opacity}: {edge: LayoutState['placement']['edge']; opacity: number}) => {
  const railStyle = edge === 'top'
    ? {left: 160, right: 160, top: 38, height: 2}
    : edge === 'bottom'
      ? {left: 160, right: 160, bottom: 10, height: 2}
      : edge === 'left'
        ? {left: 10, top: 96, bottom: 96, width: 2}
        : {right: 10, top: 96, bottom: 96, width: 2};
  return (
    <div
      className="absolute rounded-full"
      style={{
        ...railStyle,
        opacity: opacity * 0.72,
        background: `linear-gradient(${edge === 'left' || edge === 'right' ? '180deg' : '90deg'}, transparent, ${color.blue}, transparent)`,
        boxShadow: `0 0 16px ${alpha(color.blue, 0.75)}`,
      }}
    />
  );
};

const PlacementOverlay = ({local, edge}: {local: number; edge: LayoutState['placement']['edge']}) => {
  const opacity = easeOutAt(local, [LAYOUT_ACTIONS.chooseCustom, LAYOUT_ACTIONS.chooseCustom + 12], [0, 1]);
  return (
    <div className="absolute inset-0" style={{opacity}}>
      <div
        className="absolute inset-0"
        style={{background: 'radial-gradient(circle at 50% 46%, rgba(10,12,20,0.34) 0%, rgba(4,6,12,0.62) 100%)'}}
      />
      <EdgeSnapRail edge={edge} opacity={opacity} />
      <div
        className="absolute flex flex-col items-center gap-4"
        style={{
          left: 344,
          top: 383,
          width: 592,
          padding: '16px 26px',
          borderRadius: 18,
          background: 'rgba(18,19,26,0.78)',
          backdropFilter: GLASS_BLUR,
          WebkitBackdropFilter: GLASS_BLUR,
          border: `1px solid ${white(0.14)}`,
          boxShadow: '0 22px 54px rgba(0,0,0,0.55)',
          transform: `translateY(${(1 - opacity) * 8}px)`,
        }}
      >
        <div className="text-center text-[15px] font-medium" style={{color: white(0.94)}}>Drag the pill to a screen edge. Press Return to finish or Esc to cancel.</div>
        <div className="flex gap-3">
          <div className="rounded-full px-[18px] py-[7px] text-[12px] font-medium" style={{background: white(0.12), border: `1px solid ${white(0.1)}`}}>Cancel</div>
          <div className="rounded-full px-[22px] py-[7px] text-[12px] font-semibold" style={{background: color.blue, boxShadow: `0 6px 18px ${alpha(color.blue, 0.45)}`}}>Done</div>
        </div>
      </div>
    </div>
  );
};

const PetImportSheet = ({state, frame, fps}: {state: LayoutState; frame: number; fps: number}) => {
  const sheetIn = clamp01(springAt(state.local, fps, LAYOUT_ACTIONS.chooseFile, FilmMotion.pop, 14));
  const stepIn = state.importStage !== 'file' ? easeOutAt(state.local, [LAYOUT_ACTIONS.importSheet, LAYOUT_ACTIONS.importSheet + 8], [0, 1]) : 1;
  return (
    <>
      <div className="absolute inset-0" data-feature="pet.import" data-import-stage={state.importStage} style={{background: black(0.42 * sheetIn)}} />
      <GlassPanel
        radius={14}
        tint="rgba(26,27,32,0.96)"
        opacity={sheetIn}
        style={{left: 440, top: 272, width: 400, padding: 24, transform: `scale(${0.95 + 0.05 * sheetIn})`}}
      >
        <div style={{opacity: stepIn}}>
          <div className="mb-4 h-[24px] text-[18px] leading-[24px] font-semibold">{state.importStage === 'file' ? 'Choose a pet image' : 'Import pet'}</div>
          <div className="mb-4 flex h-[32px] items-center gap-3 text-[13px]">
            <ImageIcon size={20} color={color.blue} />
            <span>Pocket Chick.png</span>
            <div className="ml-auto"><LayoutPet pet={layoutPets.chick} frame={frame} fps={fps} size={32} /></div>
          </div>
          {state.importStage === 'file' ? (
            <>
              <div className="h-[16px] text-[11px] text-label-2">Images and videos</div>
              <div className="mt-4 flex justify-end text-[12px] font-medium"><span className="rounded-[6px] px-4 py-[7px]" style={{background: color.blue}}>Open</span></div>
            </>
          ) : (
            <>
              <div className="mb-[5px] h-[14px] text-[11px] leading-[14px] text-label-2">Pet name</div>
              <div className="h-[32px] rounded-[6px] border px-2 py-[6px] text-[13px]" style={{background: white(0.06), borderColor: color.blue}}>{state.name}<span style={{opacity: state.importStage === 'name' ? 1 : 0}}>|</span></div>
              <div className="mt-3 h-[32px] text-[11px] leading-[16px] text-label-2">Images and videos · up to 30 seconds · 100 MB maximum</div>
              <div className="mt-5 flex h-[30px] items-center justify-end gap-3 text-[12px] font-medium">
                <span className="mr-auto text-label-2">{state.importStage === 'processing' ? 'Importing…' : ''}</span>
                <span className="rounded-[6px] px-3 py-[6px]" style={{background: color.fillControl}}>Cancel</span>
                <span className="rounded-[6px] px-3 py-[6px]" style={{background: color.blue}}>Import pet</span>
              </div>
            </>
          )}
        </div>
      </GlassPanel>
    </>
  );
};

export const SceneLayouts = ({duration = LAYOUTS_DURATION}: {duration?: number; globalFrom?: number}) => {
  const frame = useCurrentFrame();
  const {fps} = useVideoConfig();
  const state = layoutStateAt(frame, duration);
  const label = state.pets ? `${state.petName} · ${state.petSide === 'left' ? 'Left' : 'Right'} side`
    : state.style === 'notch' ? 'Notch mode'
      : state.placement.mode === 'camera' ? 'Dynamic Island mode · Camera position'
        : `Dynamic Island mode · Custom position · ${state.placement.edge.charAt(0).toUpperCase() + state.placement.edge.slice(1)} edge`;
  const headingOpacity = state.pets
    ? easeOutAt(state.local, [LAYOUT_ACTIONS.pets, LAYOUT_ACTIONS.pets + 14], [0, 1])
    : clamp01(linear(state.local, [8, 28], [0, 1])) * linear(state.local, [LAYOUT_ACTIONS.pets - 10, LAYOUT_ACTIONS.pets], [1, 0]);
  const petIn = state.pets ? clamp01(springAt(state.local, fps, LAYOUT_ACTIONS.pets, FilmMotion.pop, 16)) : 0;

  return (
    <>
      <Wallpaper dim={0.1} mood="hero" frame={frame} />
      <MenuBar appName="zisla" menus={['File', 'Edit', 'View', 'Window', 'Help']} />
      <Headline lines={[state.pets ? 'Companions right beside the island.' : 'Notch, pill, or any screen edge.']} top={108} size={38} opacity={headingOpacity} />
      <div className="absolute inset-x-0 text-center text-[18px] font-medium" style={{top: 173, color: white(0.82), opacity: headingOpacity}}>{label}</div>
      {state.editing ? <PlacementOverlay local={state.local} edge={state.placement.edge} /> : <SettingsWindow state={state} frame={frame} fps={fps} />}
      {state.style === 'notch' ? (
        <div data-feature="island.notch" data-layout-style="notch" data-placement="camera" data-edge="top">
          <Island reveal={0} height={34} wing={40} left={<ProviderLogo provider="claude" size={20} />} right={<span className="text-[12px] font-semibold" data-active-tasks={3}>3</span>} />
        </div>
      ) : <FloatingPill state={state} fps={fps} />}
      <Notch />
      {!state.editing && state.placement.mode === 'custom' ? <div data-feature="island.custom.confirmed" data-edge={state.placement.edge} /> : null}
      {state.pets ? (
        <div className="absolute" data-feature={`pet.${state.petSide}`} data-pet-side={state.petSide} style={{left: state.petRect.x, top: state.petRect.y, opacity: petIn, transform: `scale(${0.8 + 0.2 * petIn})`}}>
          <LayoutPet pet={state.pet} frame={frame} fps={fps} size={state.petRect.height} />
        </div>
      ) : null}
      {state.importStage === 'imported' ? <div data-feature="pet.imported" data-pet-name={state.petName} /> : null}
      {state.importStage === 'file' || state.importStage === 'name' || state.importStage === 'processing' ? <PetImportSheet state={state} frame={frame} fps={fps} /> : null}
      <Cursor x={state.cursor.x} y={state.cursor.y} pressed={state.pressed ? 1 : 0} opacity={clamp01(linear(state.local, [0, 12], [0, 1]))} />
      <ClickRipple x={PLACEMENT_CONFIRM.x} y={PLACEMENT_CONFIRM.y} progress={state.confirmation} />
      <Caption text={state.pets ? 'Built-in companions, or import your own image, GIF, or video.' : 'Snaps to the camera or docks along any screen border.'} opacity={fadeWindow(state.local, 24, LAYOUTS_DURATION - 8, 14)} bottom={60} size={16} />
      {state.pets ? <div className="absolute inset-x-0 text-center text-[9px] text-label-2" style={{bottom: 6, opacity: petIn}}>Pet art: Kenney Animal Pack Redux · CC0 1.0</div> : null}
      <ChapterBeat frame={frame} kicker="ADAPTIVE" title="Any edge." accent={color.blue} duration={44} />
    </>
  );
};
