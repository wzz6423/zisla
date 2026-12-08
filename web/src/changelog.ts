import { latestRelease, repositoryLinks, type ChangelogEntry, type SiteContent } from './content';
import { escapeHtml, icon } from './markup';

const changelogPageSize = 5;

export function renderChangelog(content: SiteContent, changelogEntries: readonly ChangelogEntry[]) {
  const changelogPageCount = Math.max(1, Math.ceil(changelogEntries.length / changelogPageSize));
  const releaseCount = String(changelogEntries.length).padStart(2, '0');
  const changelogTimelineMarkup = changelogEntries
    .map((release, index) => {
      const isLatest = index === 0;
      const page = Math.floor(index / changelogPageSize) + 1;
      const releasePage = repositoryLinks.github + '/releases/tag/' + release.version;
      const notesMarkup = (content.changelog.releaseNotes[release.version] ?? release.notes)
        .map(
          (note) =>
            '<li class="changelog-note"><span class="changelog-note-mark" aria-hidden="true">+</span><span class="changelog-note-text">' +
            escapeHtml(note) +
            '</span></li>',
        )
        .join('');
      const badgeMarkup = isLatest
        ? '<span class="changelog-release-badge">' +
          escapeHtml(content.changelog.latestBadge) +
          '</span>'
        : '';
      return (
        '<li class="changelog-release reveal-step' +
        (isLatest ? ' changelog-release-latest' : '') +
        (page === 1 ? '' : ' is-hidden') +
        '" data-changelog-page="' +
        page +
        '" style="--reveal-index: ' +
        (index % changelogPageSize) +
        '"><div class="changelog-release-head"><a class="changelog-release-version changelog-release-link" href="' +
        releasePage +
        '" target="_blank" rel="noreferrer" aria-label="' +
        escapeHtml(content.download.releaseCtaAriaLabel) +
        '">' +
        escapeHtml(release.version) +
        icon('arrow-up-right', 16) +
        '</a>' +
        badgeMarkup +
        '<span class="changelog-release-date">' +
        escapeHtml(release.date) +
        '</span></div><ul class="changelog-notes">' +
        notesMarkup +
        '</ul></li>'
      );
    })
    .join('');
  const changelogPagerMarkup =
    changelogPageCount > 1
      ? '<nav class="changelog-pager" aria-label="' +
        escapeHtml(content.changelog.pagerAriaLabel) +
        '"><button class="changelog-pager-btn changelog-pager-step" type="button" data-changelog-nav="prev" aria-label="' +
        escapeHtml(content.changelog.prevPageLabel) +
        '">' +
        escapeHtml(content.changelog.prevPageLabel) +
        '</button><span class="changelog-pager-status"><input class="changelog-pager-input" type="number" inputmode="numeric" min="1" max="' +
        changelogPageCount +
        '" value="1" aria-label="' +
        escapeHtml(content.changelog.pagerAriaLabel) +
        '" /><span class="changelog-pager-total" aria-hidden="true">/ ' +
        String(changelogPageCount).padStart(2, '0') +
        '</span></span><button class="changelog-pager-btn changelog-pager-step" type="button" data-changelog-nav="next" aria-label="' +
        escapeHtml(content.changelog.nextPageLabel) +
        '">' +
        escapeHtml(content.changelog.nextPageLabel) +
        '</button></nav>'
      : '';
  const changelogSectionMarkup =
    '<section class="section changelog-section" id="changelog"><div class="section-wrap"><div class="section-heading reveal"><div><p class="eyebrow">' +
    escapeHtml(content.changelog.eyebrow) +
    '</p><h2 class="section-title">' +
    escapeHtml(content.changelog.title) +
    '</h2></div></div><dl class="changelog-stats reveal" aria-label="' +
    escapeHtml(content.changelog.ariaLabel) +
    '"><div class="changelog-stat"><dt>' +
    escapeHtml(content.changelog.releaseCountLabel) +
    '</dt><dd>' +
    releaseCount +
    '</dd></div><div class="changelog-stat"><dt>' +
    escapeHtml(content.changelog.latestLabel) +
    '</dt><dd>' +
    escapeHtml(latestRelease.version) +
    '</dd></div><div class="changelog-stat"><dt>' +
    escapeHtml(content.changelog.shippedLabel) +
    '</dt><dd>' +
    escapeHtml(latestRelease.date) +
    '</dd></div></dl><ol class="changelog-timeline reveal-sequence">' +
    changelogTimelineMarkup +
    '</ol>' +
    changelogPagerMarkup +
    '</div></section>';
  return changelogSectionMarkup;
}

export const setupChangelogPagination = (root: Document) => {
  const timeline = root.querySelector<HTMLOListElement>('.changelog-timeline');
  if (!timeline) return;
  const pager = root.querySelector<HTMLElement>('.changelog-pager');
  const items = Array.from(timeline.querySelectorAll<HTMLLIElement>('.changelog-release'));
  const input = pager?.querySelector<HTMLInputElement>('.changelog-pager-input');
  const prevBtn = pager?.querySelector<HTMLButtonElement>('[data-changelog-nav="prev"]');
  const nextBtn = pager?.querySelector<HTMLButtonElement>('[data-changelog-nav="next"]');
  if (!pager || !input || !prevBtn || !nextBtn) return;
  const pageCount = Math.max(1, Math.ceil(items.length / changelogPageSize));
  let current = 0;
  const showPage = (page: number) => {
    current = Math.min(pageCount, Math.max(1, Math.trunc(page) || 1));
    // Off-page cards are display:none; their reveal opacity comes from the visible sequence parent.
    timeline.classList.add('visible');
    items.forEach((item, index) => {
      item.classList.toggle('is-hidden', Math.floor(index / changelogPageSize) + 1 !== current);
    });
    input.value = String(current);
    prevBtn.disabled = current <= 1;
    nextBtn.disabled = current >= pageCount;
  };
  prevBtn.addEventListener('click', () => showPage(current - 1));
  nextBtn.addEventListener('click', () => showPage(current + 1));
  const commitInput = () => showPage(Number(input.value));
  input.addEventListener('change', commitInput);
  input.addEventListener('keydown', (event) => {
    if (event.key === 'Enter') {
      event.preventDefault();
      commitInput();
    }
  });
  showPage(1);
};
