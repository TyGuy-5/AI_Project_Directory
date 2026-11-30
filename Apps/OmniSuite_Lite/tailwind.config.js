/** @type {import('tailwindcss').Config} */
export default {
  content: [
    "./index.html",
    "./src/**/*.{js,ts,jsx,tsx}",
  ],
  darkMode: 'class',
  theme: {
    extend: {
      colors: {
        brand: {
          blue: '#0066cc',
          office: '#d83b01',
          excel: '#107c41',
          word: '#185abd',
          powerpoint: '#c43e1c',
          photoshop: '#31a8ff',
          illustrator: '#ff9a00',
          premiere: '#ea77ff',
          acrobat: '#e5252a'
        }
      },
      fontFamily: {
        sans: ['Inter', 'system-ui', '-apple-system', 'Segoe UI', 'Roboto', 'sans-serif'],
        mono: ['JetBrains Mono', 'Fira Code', 'Courier New', 'monospace']
      }
    },
  },
  plugins: [],
}
