import { guideIds, launchFilmMedia, workflowExcerpts, workflowIds, type SiteContent } from './content';
import { escapeHtml, icon } from './markup';

export const renderHelp = (content: SiteContent) =>
  '<section class="section help-section" id="help"><div class="section-wrap"><div class="section-heading reveal"><div><h1 class="section-title">' +
    escapeHtml(content.help.title) + '</h1></div><p class="section-lede">' + escapeHtml(content.help.lede) +
    '</p></div><div class="help-search-bar"><span class="help-search-icon" aria-hidden="true">' + icon('search', 16) +
    '</span><input class="help-search-input" id="helpSearch" type="search" autocomplete="off" placeholder="' +
    escapeHtml(content.help.searchPlaceholder) + '" aria-label="' + escapeHtml(content.help.searchPlaceholder) +
    '" /><button class="help-search-clear" id="helpSearchClear" type="button" hidden aria-label="' +
    escapeHtml(content.help.searchClearLabel) + '" title="' + escapeHtml(content.help.searchClearLabel) + '">' +
    icon('x', 14) + '</button></div><nav class="guide-nav" aria-label="' + escapeHtml(content.help.title) + '">' +
    guideIds.map((id) => '<a href="#guide-' + id + '">' + escapeHtml(content.help.guides[id].title) + '</a>').join('') +
    '</nav><p class="help-search-empty" id="helpSearchEmpty" hidden role="status">' +
    escapeHtml(content.help.searchEmpty) + '</p><div class="guide-list">' + guideIds.map((id) => {
      const guide = content.help.guides[id];
      return '<article class="user-guide reveal" id="guide-' + id + '"><h2><a href="#guide-' + id + '">' +
        escapeHtml(guide.title) + '</a></h2><p>' + escapeHtml(guide.summary) + '</p><dl><dt>' +
        escapeHtml(content.help.labels.entry) + '</dt><dd>' + escapeHtml(guide.entry) +
        '</dd></dl><ol>' + guide.steps.map((step) => '<li>' + escapeHtml(step) + '</li>').join('') + '</ol><dl>' +
        (['shortcuts', 'permissions', 'output'] as const).map((field) => '<dt>' +
          escapeHtml(content.help.labels[field]) + '</dt><dd>' + escapeHtml(guide[field]) + '</dd>').join('') +
        '</dl></article>';
    }).join('') + '</div><h2 class="help-subtitle">' + escapeHtml(content.help.workflowsTitle) +
    '</h2><p class="section-lede">' + escapeHtml(content.help.videoNotice) + '</p><div class="help-workflows">' +
    workflowIds.map((id) => {
      const workflow = content.help.workflows[id];
      const excerpt = workflowExcerpts[id];
      return '<article class="workflow-example reveal" id="workflow-' + id + '"><h3>' +
        escapeHtml(workflow.title) + '</h3><ol>' + workflow.steps.map((step) => '<li>' + escapeHtml(step) + '</li>').join('') +
        '</ol><video class="workflow-video" controls playsinline preload="none" width="1920" height="1080" aria-label="' +
        escapeHtml(workflow.title) + '" src="' + launchFilmMedia.video + '#t=' + excerpt.start + ',' + excerpt.end + '"></video><p><a href="' + launchFilmMedia.video + '#t=' + excerpt.start + ',' + excerpt.end + '">' +
        escapeHtml(content.help.excerptLabel) + ' <bdi>' + excerpt.start + '–' + excerpt.end + '</bdi></a> · <a href="#guide-' +
        excerpt.guide + '">' + escapeHtml(content.help.guideLinkLabel) + '</a></p></article>';
    }).join('') + '</div><h2 class="help-subtitle">' + escapeHtml(content.help.preferencesTitle) +
    '</h2><ul class="help-preferences">' + content.help.preferences.map((item) => '<li>' + escapeHtml(item) + '</li>').join('') +
    '</ul></div></section>';
