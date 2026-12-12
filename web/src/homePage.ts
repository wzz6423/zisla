import {
  brewInstallCommand, crossModuleFeatureCategory, crossModuleFeatureIcons, crossModuleFeatureIds,
  documentationCardIds, documentationLink, downloadLinks, downloadNoteIds, extensionCategoryKeys,
  faqIds, flowStepIds, format, islandStageModeIds, launchFilmMedia, latestRelease, proofIds, repositoryLinks,
  runCommand, showcaseGroupKeys, showcaseModuleGroups, supportedAITools, zislactlCommandTemplate,
  type ChangelogEntry, type SiteContent,
} from './content';
import type { SiteLocale } from './locales';
import { escapeHtml, icon } from './markup';
import { renderChangelog } from './changelog';

export const getZislactlCommand = (content: SiteContent) =>
  zislactlCommandTemplate.replace('{title}', content.ai.zislactlTaskTitle);

const renderCopyButton = (id: string, ariaLabel: string, title: string) =>
  '<button class="code-copy" id="' + id + '" type="button" aria-label="' + escapeHtml(ariaLabel) +
  '" title="' + escapeHtml(title) + '">' +
  '<span class="code-copy-icon icon-copy" aria-hidden="true">' + icon('copy', 15) + '</span>' +
  '<span class="code-copy-icon icon-check" aria-hidden="true">' + icon('check', 15) + '</span>' +
  '</button>';

const renderChoices = (group: string, label: string, choices: [string, string][]) =>
  '<div class="pill-tabs" role="group" data-pill-group="' + group + '" aria-label="' + escapeHtml(label) + '">' +
  choices.map(([id, title], index) =>
    '<button type="button" value="' + id + '" aria-pressed="' + (index === 0) + '">' + escapeHtml(title) + '</button>',
  ).join('') + '</div>';

const renderIslandStage = (stage: SiteContent['hero']['stage']) => {
  const captions = islandStageModeIds.map((id, index) => {
    const mode = stage.modes[id];
    return '<div data-stage-caption="' + id + '" aria-hidden="' + (index !== 0) + '"><strong>' +
      escapeHtml(mode.title) + '</strong><p>' + escapeHtml(mode.summary) + '</p></div>';
  }).join('');
  const next = escapeHtml(stage.waveButton);
  const bars = '<span class="level-bars"><i></i><i></i><i></i><i></i><i></i></span>';

  return `<section class="island-stage" id="islandStage" data-mode="capsules" data-style="flat" aria-label="${escapeHtml(stage.ariaLabel)}">
    <div class="stage-viewport">
      <div class="stage-wallpaper" aria-hidden="true"></div>
      <div class="wave-field" aria-hidden="true"></div>
      <div class="stage-menubar" dir="ltr" aria-hidden="true">
        <strong>zisla</strong><span>${icon('wifi', 15)}${icon('battery-full', 19)} 9:41</span>
      </div>
      <div class="island-assembly" dir="ltr">
        <span class="side-capsule quota" aria-hidden="true"><i></i>78%</span>
        <button class="island-shell" type="button" data-next-mode aria-label="${next}" title="${next}">
          <span class="island-view island-capsules" aria-hidden="true">
            <i class="luminous-dot"></i>zisla${bars}
          </span>
          <span class="island-view island-ai" aria-hidden="true">
            <span>${icon('bot')} Codex <b>68%</b></span><i class="track" style="--progress: 68%"></i>
            <span>${icon('command')} Claude Code <b>92%</b></span><i class="track" style="--progress: 92%"></i>
          </span>
          <span class="island-view island-media" aria-hidden="true">
            <i class="album"></i><span><strong>${escapeHtml(launchFilmMedia.music.title)}</strong>${escapeHtml(launchFilmMedia.music.artist)}<i class="track" style="--progress: 56%"></i></span>${bars}
          </span>
          <span class="island-view island-focus" aria-hidden="true">
            <span><strong>25:00</strong>${icon('sun', 17)}</span><i class="timer-dial"></i>
          </span>
          <span class="island-view island-quickActions" aria-hidden="true">
            <code>${escapeHtml(brewInstallCommand)}</code>
            <span>${icon('command', 14)}N <i></i> ${icon('copy', 14)} <i></i> ⇧⌘S</span>
          </span>
        </button>
        <span class="side-capsule transfer" aria-hidden="true">${icon('arrow-down-to-line', 14)}64%</span>
      </div>
      <div class="stage-toolbar">
        <span class="stage-status"><i class="luminous-dot" aria-hidden="true"></i>${escapeHtml(stage.statusLabel)}</span>
        ${renderChoices('island-style', stage.styleLabel, [['flat', stage.styleFlat], ['skeuomorphic', stage.styleSkeuomorphic]])}
      </div>
    </div>
    <div class="stage-footer">
      ${renderChoices('island-mode', stage.ariaLabel, islandStageModeIds.map((id) => [id, stage.modes[id].label]))}
      <div class="stage-description">
        <div class="stage-captions" aria-live="polite" aria-atomic="true">${captions}</div>
        <button class="stage-next" type="button" data-next-mode aria-label="${next}" title="${next}">${icon('waves', 19)}</button>
      </div>
    </div>
  </section>`;
};

export function renderHome(content: SiteContent, locale: SiteLocale, headerMarkup: string,
  filmSectionMarkup: string, releases: readonly ChangelogEntry[],
  getSupportedAITools = supportedAITools) {
  const heroTitle = content.hero.title.replace(/^([^<]+)<br>/, '<span class="hero-word">$1</span>');
  const sectionProgressMarkup = [
    ['top', content.header.brandHomeAriaLabel],
    ['showcase', content.showcase.eyebrow],
    ['capabilities', content.extensions.eyebrow],
    ['ai', content.ai.eyebrow],
    ['how-it-works', content.flow.eyebrow],
    ['download', content.download.eyebrow],
    ['faq', content.faq.eyebrow],
    ['developers', content.developers.eyebrow],
    ['changelog', content.changelog.eyebrow],
  ]
    .map(([id, label]) =>
      '<a class="section-progress-link" href="#' + id + '" aria-label="' + escapeHtml(label) +
      '"><span class="section-progress-label" aria-hidden="true">' + escapeHtml(label) + '</span></a>',
    )
    .join('');
  const renderMarquee = (items: readonly string[], variant: 'features' | 'tools') => {
    const group = items.map((item) => '<span>' + escapeHtml(item) + '</span>').join('');
    return '<div class="marquee marquee-' + variant + '" aria-hidden="true"><div class="marquee-track">' +
      '<div class="marquee-group">' + group + '</div><div class="marquee-group">' + group + '</div></div></div>';
  };
  const showcaseFilterMarkup = renderChoices('showcase-filter', content.showcase.ariaLabel, [
    ['all', content.showcase.filterAllLabel],
    ...showcaseGroupKeys.map((id): [string, string] => [id, content.showcase.groupNames[id]]),
  ]);

  const workflowMarkup = showcaseGroupKeys
    .map((group, groupIndex) => {
      const modules = showcaseModuleGroups.filter((module) => module.group === group);
      const moduleMarkup = modules
        .map((module, moduleIndex) => {
          const copy = content.showcase.modules[module.id];
          return (
            '<article class="workflow-module reveal-step" style="--reveal-index: ' +
            (moduleIndex + 1) +
            '">' +
            '<span class="workflow-module-order">' +
            String(moduleIndex + 1).padStart(2, '0') +
            '</span>' +
            '<div class="workflow-module-copy"><h4>' +
            escapeHtml(copy.name) +
            '</h4><p>' +
            escapeHtml(copy.caption) +
            '</p><ul class="workflow-points" aria-label="' +
            escapeHtml(format(content.showcase.pointsAriaLabel, { name: copy.name })) +
            '">' +
            copy.points.map((point) => '<li>' + escapeHtml(point) + '</li>').join('') +
            '</ul></div></article>'
          );
        })
        .join('');
      return (
        '<section class="workflow-group reveal-sequence" data-group="' + group + '"><header class="workflow-group-head reveal-step" style="--reveal-index: 0">' +
        '<span class="workflow-group-order">' +
        String(groupIndex + 1).padStart(2, '0') +
        '</span><h3>' +
        escapeHtml(content.showcase.groupNames[group]) +
        '</h3><span class="workflow-group-count">' +
        escapeHtml(format(content.showcase.groupCount, { count: modules.length })) +
        '</span></header><div class="workflow-module-list">' +
        moduleMarkup +
        '</div></section>'
      );
    })
    .join('');

  const aiTools = getSupportedAITools();
  const toolMarkup = aiTools
    .map((tool) => '<li class="tool-chip"><span class="tool-chip-dot" aria-hidden="true"></span>' + escapeHtml(tool) + '</li>')
    .join('');

  const extensionFilterMarkup = renderChoices('extension-filter', content.extensions.filterAriaLabel,
    extensionCategoryKeys.map((id) => [id, content.extensions.categories[id]]));

  const crossModuleMarkup = crossModuleFeatureIds
    .map((featureId, index) => {
      const feature = content.extensions.features[featureId];
      const category = crossModuleFeatureCategory[featureId];
      return (
        '<article class="extension-item reveal-step" data-category="' + category + '" style="--reveal-index: ' +
        index +
        '"><header class="extension-item-head"><span class="extension-item-order">' +
        String(index + 1).padStart(2, '0') +
        '</span><span class="extension-item-icon">' +
        icon(crossModuleFeatureIcons[featureId], 18) +
        '</span><h3>' +
        escapeHtml(feature.title) +
        '</h3></header><p>' +
        escapeHtml(feature.description) +
        '</p><span class="extension-item-detail">' +
        escapeHtml(feature.detail) +
        '</span></article>'
      );
    })
    .join('');

  const docsMarkup = documentationCardIds
    .map((docId, index) => {
      const doc = content.developers.docs[docId];
      const link = documentationLink(docId, locale);
      return (
        '<a class="doc-link reveal-step" style="--reveal-index: ' +
        index +
        '" href="' +
        escapeHtml(link.url) +
        '" target="_blank" rel="noreferrer"><span><span class="mono-label">' +
        escapeHtml(doc.title) +
        '</span><span class="doc-description">' +
        escapeHtml(doc.description) +
        '</span></span>' +
        icon('arrow-up-right', 16) +
        '</a>'
      );
    })
    .join('');

  const faqMarkup = faqIds
    .map((faqId) => {
      const item = content.faq.items[faqId];
      return (
        '<details class="faq-item reveal"><summary>' +
        escapeHtml(item.question) +
        icon('plus', 18) +
        '</summary><div class="faq-answer">' +
        item.answer +
        '</div></details>'
      );
    })
    .join('');

  const flowMarkup = flowStepIds
    .map((stepId, index) => {
      const step = content.flow.steps[stepId];
      return (
        '<li class="flow-step reveal-step" style="--reveal-index: ' +
        index +
        '"><span class="flow-step-number">' +
        String(index + 1).padStart(2, '0') +
        '</span><div><span class="flow-step-phase">' +
        escapeHtml(step.phase) +
        '</span><h3>' +
        escapeHtml(step.title) +
        '</h3><p>' +
        escapeHtml(step.desc) +
        '</p></div></li>'
      );
    })
    .join('');

  const renderDownloadNote = (noteId: (typeof downloadNoteIds)[number]) => {
    const note = content.download.notes[noteId];
    let value = escapeHtml(note.value);
    if (noteId === 'architectures') {
      value = '<a href="' + latestRelease.releasePage + '" target="_blank" rel="noreferrer">' + value + '</a>';
    } else if (noteId === 'mirror') {
      value =
        '<a href="' +
        (downloadLinks[1]?.url ?? repositoryLinks.gitee + '/releases') +
        '" target="_blank" rel="noreferrer">' +
        value +
        '</a>';
    }
    return '<div class="download-note"><dt>' + escapeHtml(note.term) + '</dt><dd>' + value + '</dd></div>';
  };

  const proofMarkup = proofIds
    .map((id, index) => {
      const item = content.proof.items[id];
      const title = id === 'modules' ? format(item.title, { count: showcaseModuleGroups.length }) : item.title;
      return (
        '<div class="proof-item reveal-step" style="--reveal-index: ' +
        index +
        '"><strong>' +
        escapeHtml(title) +
        '</strong><span>' +
        escapeHtml(item.desc) +
        '</span></div>'
      );
    })
    .join('');

  return (
    '<nav class="section-progress-nav" aria-label="' + escapeHtml(content.header.navAriaLabel) + '">' +
    sectionProgressMarkup + '</nav><main><section class="hero" id="top">' +
    headerMarkup + '<div class="section-wrap hero-inner"><div class="hero-copy"><p class="eyebrow eyebrow-pill"><span class="luminous-dot" aria-hidden="true"></span><span>' +
    escapeHtml(content.hero.eyebrow) +
    '</span><span class="eyebrow-version">' + escapeHtml(latestRelease.version) + '</span></p><h1 class="hero-title">' +
    heroTitle +
    '</h1><p class="hero-lede">' + escapeHtml(content.hero.lede) +
    '</p><div class="hero-actions"><a class="button button-primary button-luminous" href="' +
    latestRelease.dmg +
    '" download aria-label="' +
    escapeHtml(content.hero.downloadCtaAriaLabel) +
    '">' +
    icon('download', 16) +
    escapeHtml(content.hero.downloadCta) +
    '</a><a class="button button-ghost" href="' +
    repositoryLinks.github +
    '" target="_blank" rel="noreferrer" aria-label="' +
    escapeHtml(content.hero.sourceCtaAriaLabel) +
    '">' +
    icon('code-2', 15) +
    escapeHtml(content.hero.sourceCta) +
    '</a></div></div>' + renderIslandStage(content.hero.stage) + '<ul class="hero-hints">' +
    content.hero.hints.map((hint) => '<li>' + icon('check', 13) + '<span>' + escapeHtml(hint) + '</span></li>').join('') +
    '</ul></div></section>' +
    renderMarquee(showcaseModuleGroups.map((module) => content.showcase.modules[module.id].name), 'features') +
    '<section class="proof-band" aria-label="' +
    escapeHtml(content.proof.ariaLabel) +
    '"><div class="section-wrap proof-grid reveal-sequence">' +
    proofMarkup +
    '</div></section><section class="section" id="showcase"><div class="section-wrap"><div class="section-heading reveal"><div><p class="eyebrow">' +
    escapeHtml(content.showcase.eyebrow) +
    '</p><h2 class="section-title">' +
    content.showcase.title +
    '</h2></div><p class="section-lede">' +
    escapeHtml(content.showcase.lede) +
    '</p></div>' + showcaseFilterMarkup + '<div class="workflow-overview" aria-label="' +
    escapeHtml(content.showcase.ariaLabel) +
    '"><aside class="workflow-summary reveal"><span class="summary-number" aria-hidden="true">' + showcaseModuleGroups.length + '</span><span class="mono-label">' +
    escapeHtml(format(content.showcase.summaryMono, { modules: showcaseModuleGroups.length, groups: showcaseGroupKeys.length })) +
    '</span><p>' +
    escapeHtml(content.showcase.summaryLede) +
    '</p><span>' +
    escapeHtml(format(content.showcase.summaryNote, { modules: showcaseModuleGroups.length, features: crossModuleFeatureIds.length })) +
    '</span></aside><div class="workflow-groups">' +
    workflowMarkup +
    '</div></div></div></section><section class="section extensions-section" id="capabilities"><div class="section-wrap"><div class="section-heading reveal"><div><p class="eyebrow">' +
    escapeHtml(content.extensions.eyebrow) +
    '</p><h2 class="section-title">' +
    content.extensions.title +
    '</h2></div><p class="section-lede">' +
    escapeHtml(content.extensions.lede) +
    '</p></div>' + extensionFilterMarkup + '<div class="extension-overview" aria-label="' +
    escapeHtml(content.extensions.ariaLabel) +
    '"><aside class="extension-summary reveal"><span class="mono-label">' +
    escapeHtml(content.extensions.summaryMono) +
    '</span><p>' +
    escapeHtml(content.extensions.summaryLede) +
    '</p><span>' +
    escapeHtml(content.extensions.summaryNote) +
    '</span></aside><div class="extension-list reveal-sequence">' +
    crossModuleMarkup +
    '</div></div></div></section>' + renderMarquee(aiTools, 'tools') + '<section class="section ai-section" id="ai"><div class="section-wrap"><div class="section-heading reveal"><div><p class="eyebrow">' +
    escapeHtml(content.ai.eyebrow) +
    '</p><h2 class="section-title">' +
    content.ai.title +
    '</h2></div><p class="section-lede">' +
    escapeHtml(content.ai.lede) +
    '</p></div><div class="ai-overview"><aside class="ai-summary reveal"><span class="mono-label">' +
    escapeHtml(content.ai.summaryMono) +
    '</span><p>' +
    escapeHtml(content.ai.summaryLede) +
    '</p></aside><div class="ai-detail-list reveal-sequence"><article class="ai-detail reveal-step" style="--reveal-index: 0"><span class="ai-detail-order">01</span><div><h3>' +
    escapeHtml(format(content.ai.toolsHeading, { tools: aiTools.length })) +
    '</h3><p>' +
    escapeHtml(content.ai.toolsLede) +
    '</p><ul class="tool-list" aria-label="' +
    escapeHtml(content.ai.toolsAriaLabel) +
    '">' +
    toolMarkup +
    '</ul></div></article><article class="ai-detail reveal-step" style="--reveal-index: 1"><span class="ai-detail-order">02</span><div><h3>' +
    escapeHtml(content.ai.boundariesHeading) +
    '</h3><ul class="privacy-list">' +
    content.ai.privacyPoints.map((point) => '<li>' + icon('shield', 15) + '<span>' + escapeHtml(point) + '</span></li>').join('') +
    '</ul></div></article><article class="ai-detail reveal-step" style="--reveal-index: 2"><span class="ai-detail-order">03</span><div><h3>' +
    escapeHtml(content.ai.bridgeHeading) +
    '</h3><p>' +
    escapeHtml(content.ai.bridgeLede) +
    '</p><div class="command-box"><code>' +
    escapeHtml(getZislactlCommand(content)) +
    '</code>' + renderCopyButton('copyZislactl', content.ai.copyZislactlAriaLabel, content.common.copyCommandTitle) +
    '</div></div></article></div></div></div></section><section class="section flow-section" id="how-it-works"><div class="section-wrap"><div class="section-heading reveal"><div><p class="eyebrow">' +
    escapeHtml(content.flow.eyebrow) +
    '</p><h2 class="section-title">' +
    content.flow.title +
    '</h2></div><p class="section-lede">' +
    escapeHtml(content.flow.lede) +
    '</p></div><div class="flow-overview" aria-label="' +
    escapeHtml(content.flow.ariaLabel) +
    '"><aside class="flow-summary reveal"><span class="mono-label">' +
    escapeHtml(content.flow.summaryMono) +
    '</span><p>' +
    escapeHtml(content.flow.summaryLede) +
    '</p><span>' +
    escapeHtml(content.flow.summaryNote) +
    '</span></aside><ol class="flow-list reveal-sequence">' +
    flowMarkup +
    '</ol></div></div></section><section class="download-section" id="download"><div class="section-wrap download-layout reveal-sequence"><div class="download-copy-block reveal-step" style="--reveal-index: 0"><p class="eyebrow">' +
    escapeHtml(content.download.eyebrow) +
    '</p><h2 class="download-title">' +
    escapeHtml(content.download.title) +
    '</h2><p class="download-copy">' +
    escapeHtml(content.download.copy) +
    '</p><div class="download-actions"><a class="button button-light" href="' +
    latestRelease.dmg +
    '" download aria-label="' +
    escapeHtml(content.download.primaryCtaAriaLabel) +
    '">' +
    icon('download', 16) +
    escapeHtml(content.download.primaryCta) +
    '</a><a class="button button-ghost" href="' +
    latestRelease.releasePage +
    '" target="_blank" rel="noreferrer" aria-label="' +
    escapeHtml(content.download.releaseCtaAriaLabel) +
    '">' +
    icon('external-link', 16) +
    escapeHtml(content.download.releaseCta) +
    '</a></div><div class="download-brew"><span class="mono-label">' +
    escapeHtml(content.download.brewMono) +
    '</span><div class="command-box"><code>' +
    escapeHtml(brewInstallCommand) +
    '</code>' + renderCopyButton('copyBrewCommand', content.download.copyBrewCommandAriaLabel, content.common.copyCommandTitle) +
    '</div><p>' +
    escapeHtml(content.download.brewNote) +
    '</p></div></div><dl class="download-notes reveal-step" style="--reveal-index: 1">' +
    downloadNoteIds.map(renderDownloadNote).join('') +
    '</dl></div></section>' +
    '<section class="section faq-section" id="faq"><div class="section-wrap"><div class="section-heading reveal"><div><p class="eyebrow">' +
    escapeHtml(content.faq.eyebrow) +
    '</p><h2 class="section-title">' +
    escapeHtml(content.faq.title) +
    '</h2></div><p class="section-lede">' +
    escapeHtml(content.faq.lede) +
    '</p></div><div class="faq-list">' +
    faqMarkup +
    '</div></div></section><section class="section developers-section" id="developers"><div class="section-wrap"><div class="section-heading reveal"><div><p class="eyebrow">' +
    escapeHtml(content.developers.eyebrow) +
    '</p><h2 class="section-title">' +
    escapeHtml(content.developers.title) +
    '</h2></div><p class="section-lede">' +
    escapeHtml(content.developers.lede) +
    '</p></div><div class="docs-grid reveal-sequence">' +
    docsMarkup +
    '</div><div class="docs-detail reveal"><div><span class="mono-label">' +
    escapeHtml(content.developers.quickStartMono) +
    '</span><h3>' +
    escapeHtml(content.developers.quickStartHeading) +
    '</h3><div class="command-box"><code>' +
    escapeHtml(runCommand) +
    '</code>' + renderCopyButton('copyCommand', content.developers.copyRunCommandAriaLabel, content.common.copyCommandTitle) +
    '</div><div class="developer-actions"><a href="' +
    repositoryLinks.github +
    '" target="_blank" rel="noreferrer">' +
    icon('code-2', 14) +
    escapeHtml(content.developers.githubRepoLabel) +
    '</a><a href="' +
    repositoryLinks.gitee +
    '" target="_blank" rel="noreferrer">' +
    icon('code-2', 14) +
    escapeHtml(content.developers.giteeRepoLabel) +
    '</a><a href="' +
    latestRelease.checksum +
    '" target="_blank" rel="noreferrer">' +
    icon('check', 14) +
    escapeHtml(content.developers.checksumLabel) +
    '</a></div></div><ul class="performance-list">' +
    content.developers.performancePoints.map((point) => '<li>' + icon('check', 14) + '<span>' + escapeHtml(point) + '</span></li>').join('') +
    '</ul></div></div></section>' + renderChangelog(content, releases) + filmSectionMarkup + '</main>'
  );
}
