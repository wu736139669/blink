// Blink Light — warm, gentle default theme
var theme = {
  color: [
    '#1C1C1E',
    '#C73A3A',
    '#3A7D3A',
    '#B8860B',
    '#3B82F6',
    '#7B4FBF',
    '#0E8C8C',
    '#5C5C60',
    '#8E8E93',
    '#E04A4A',
    '#4CAF50',
    '#D4A017',
    '#60A5FA',
    '#A78BFA',
    '#22B8B8',
    '#E5E2DC',
  ],
  foreground: '#1C1C1E',
  background: '#FAF9F6',
};

term_applySexyTheme(theme);
term_set('cursor-color', 'rgba(59, 130, 246, 0.5)');
term_set('cursor-blink', true);
