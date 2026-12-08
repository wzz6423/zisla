export const icon = (name: string, size = 16) =>
  '<i data-lucide="' + name + '" width="' + size + '" height="' + size + '" aria-hidden="true"></i>';

export const escapeHtml = (value: string): string =>
  value.replace(
    /[&<>"']/g,
    (character) =>
      ({
        '&': '&amp;',
        '<': '&lt;',
        '>': '&gt;',
        '"': '&quot;',
        "'": '&#39;',
      })[character] ?? character,
  );
