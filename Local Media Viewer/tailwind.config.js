/** @type {import('tailwindcss').Config} */
export default {
  content: [
    "./index.html",
    "./src/**/*.{js,ts,jsx,tsx}",
  ],
  theme: {
    extend: {
      colors: {
        obsidian: {
          950: '#060709',
          900: '#0A0C10',
          850: '#0E1017',
          800: '#141720',
          700: '#1C202C',
          600: '#272C3D',
        },
        champagne: {
          400: '#F2D396',
          500: '#E5B869',
          600: '#C79A4B',
          700: '#9E7730',
        },
        smoke: {
          100: '#F5F5F7',
          200: '#E5E5EA',
          300: '#D1D1D6',
          400: '#AEAEB2',
          500: '#8E8E93',
          600: '#636366',
        }
      },
      fontFamily: {
        sans: [
          '-apple-system',
          'BlinkMacSystemFont',
          '"SF Pro Display"',
          '"SF Pro Text"',
          '"Helvetica Neue"',
          'system-ui',
          'sans-serif'
        ],
        serif: [
          '"New York"',
          '"Charter"',
          '"Iowan Old Style"',
          '"Georgia"',
          'serif'
        ],
        mono: [
          '"SF Mono"',
          '"Menlo"',
          '"Consolas"',
          'monospace'
        ]
      },
      backdropBlur: {
        'xs': '4px',
        '2xl': '24px',
        '3xl': '36px',
        '4xl': '48px',
      },
      boxShadow: {
        'apple-card': '0 8px 30px rgba(0, 0, 0, 0.45)',
        'apple-focus': '0 16px 40px -10px rgba(0, 0, 0, 0.7), 0 0 0 2px rgba(255, 255, 255, 0.25)',
        'apple-modal': '0 30px 90px rgba(0, 0, 0, 0.85)',
        'specular': 'inset 0 1px 1px 0 rgba(255, 255, 255, 0.15)',
        'cinematic': '0 25px 60px -15px rgba(0, 0, 0, 0.9)',
      },
      animation: {
        'glow-pulse': 'glow-pulse 4s cubic-bezier(0.4, 0, 0.6, 1) infinite',
        'subtle-zoom': 'subtle-zoom 20s ease-in-out infinite alternate',
      },
      keyframes: {
        'glow-pulse': {
          '0%, 100%': { opacity: '0.4' },
          '50%': { opacity: '0.8' },
        },
        'subtle-zoom': {
          '0%': { transform: 'scale(1)' },
          '100%': { transform: 'scale(1.05)' },
        }
      }
    },
  },
  plugins: [],
}
