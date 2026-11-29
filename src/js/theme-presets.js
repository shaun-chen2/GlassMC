/* 内置主题预设：首启引导、主题工作室、离线市场共用。 */
(function () {
  'use strict';
  const T = window.GMTheme;
  if (!T) return;

  const presets = [
    {
      id: 'liquid-glass', name: '液态玻璃', nameEn: 'Liquid Glass',
      desc: '默认观感，蓝紫玻璃与柔和描边', descEn: 'The default blue-violet glass look',
      swatches: ['#080E18', '#5F9FD6', '#8B7FE8', '#EDF4FD'],
      theme: {}
    },
    {
      id: 'paper', name: '纸白', nameEn: 'Paper',
      desc: '浅色、低对比，像一张干净的白纸', descEn: 'Light, quiet, paper-like',
      swatches: ['#F7FAFE', '#2F6FED', '#7C5CE6', '#101D33'],
      theme: {
        mode: 'light',
        colors: {
          accent: '#2F6FED', accent2: '#7C5CE6', accentHi: '#5B8DF5',
          shell: '#F7FAFE', sidebar: '#FFFFFF', card: '#FFFFFF', input: '#FFFFFF', sheet: '#FAFBFD',
          text: '#101D33', textDim: '#4A5D75', textDimmer: '#6E8098', border: '#1A304E'
        },
        alpha: { shell: 0.88, sidebar: 0.55, card: 0.70, cardHi: 0.92, input: 0.78, sheet: 0.97, border: 0.14, borderHi: 0.28, hover: 0.05, active: 0.16 },
        radius: { xl: 18, lg: 14, md: 10, sm: 7, shell: 14 },
        effects: { shadow: '0 18px 40px -26px rgba(20, 40, 70, .35)', shadowPop: '0 26px 70px -30px rgba(20, 40, 70, .32)' }
      }
    },
    {
      id: 'midnight', name: '午夜', nameEn: 'Midnight',
      desc: '近黑底 + 青蓝强调，适合夜间', descEn: 'Near-black surfaces with cyan accents',
      swatches: ['#05070B', '#38BDF8', '#818CF8', '#E5EEF9'],
      theme: {
        colors: { accent: '#38BDF8', accent2: '#818CF8', accentHi: '#7DD3FC', shell: '#05070B', sidebar: '#03050A', card: '#FFFFFF', input: '#FFFFFF', sheet: '#0B1018', text: '#E5EEF9', textDim: '#9BAEC4', textDimmer: '#6F8298', border: '#2F4A63' },
        alpha: { shell: 0.92, sidebar: 0.68, card: 0.05, cardHi: 0.085, input: 0.045, sheet: 0.98, border: 0.16, borderHi: 0.32, hover: 0.05, active: 0.16 },
        radius: { xl: 16, lg: 12, md: 9, sm: 6, shell: 12 }
      }
    },
    {
      id: 'neon', name: '霓虹', nameEn: 'Neon',
      desc: '紫粉霓虹，边界更亮', descEn: 'Purple-pink neon with brighter edges',
      swatches: ['#0B0714', '#F472B6', '#A78BFA', '#F5E9FF'],
      theme: {
        colors: { accent: '#F472B6', accent2: '#A78BFA', accentHi: '#F9A8D4', shell: '#0B0714', sidebar: '#080410', card: '#FFFFFF', input: '#FFFFFF', sheet: '#140B22', text: '#F5E9FF', textDim: '#C4A9D9', textDimmer: '#8D719F', border: '#8B5CF6' },
        alpha: { shell: 0.88, sidebar: 0.62, card: 0.06, cardHi: 0.10, input: 0.05, sheet: 0.97, border: 0.28, borderHi: 0.52, hover: 0.06, active: 0.20 },
        radius: { xl: 22, lg: 16, md: 12, sm: 8, shell: 16 },
        effects: { shadow: '0 20px 50px -22px rgba(244, 114, 182, .35)', shadowPop: '0 26px 80px -24px rgba(167, 139, 250, .4)' }
      }
    },
    {
      id: 'forest', name: '森林', nameEn: 'Forest',
      desc: '墨绿与苔藓色，安静耐看', descEn: 'Deep green with mossy accents',
      swatches: ['#07110C', '#4ADE80', '#2DD4BF', '#E8F5EC'],
      theme: {
        colors: { accent: '#4ADE80', accent2: '#2DD4BF', accentHi: '#86EFAC', shell: '#07110C', sidebar: '#040C08', card: '#FFFFFF', input: '#FFFFFF', sheet: '#0B1710', text: '#E8F5EC', textDim: '#A7C4B2', textDimmer: '#6F8F7C', border: '#3F6B52' },
        alpha: { shell: 0.86, sidebar: 0.55, card: 0.06, cardHi: 0.10, input: 0.055, sheet: 0.97, border: 0.20, borderHi: 0.38, hover: 0.055, active: 0.17 },
        radius: { xl: 16, lg: 12, md: 9, sm: 6, shell: 12 }
      }
    },
    {
      id: 'contrast', name: '高对比', nameEn: 'High Contrast',
      desc: '纯黑底、亮边框，优先可读性', descEn: 'Pure black and strong borders for readability',
      swatches: ['#000000', '#FFFFFF', '#FFD400', '#FFFFFF'],
      theme: {
        colors: { accent: '#FFD400', accent2: '#FFFFFF', accentHi: '#FFF08A', shell: '#000000', sidebar: '#000000', card: '#FFFFFF', input: '#FFFFFF', sheet: '#000000', text: '#FFFFFF', textDim: '#D8D8D8', textDimmer: '#A8A8A8', border: '#FFFFFF' },
        alpha: { shell: 1, sidebar: 1, card: 0.10, cardHi: 0.16, input: 0.08, sheet: 1, border: 0.75, borderHi: 1, hover: 0.14, active: 0.28 },
        radius: { xl: 4, lg: 3, md: 2, sm: 2, shell: 0 },
        effects: { shadow: 'none', shadowPop: 'none', borderWidth: 2 }
      }
    }
  ];

  T.PRESETS = presets;
})();
