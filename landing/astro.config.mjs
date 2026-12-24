import { defineConfig } from 'astro/config';
import tailwindcss from '@tailwindcss/vite';

export default defineConfig({
  site: 'https://berightbeside.web.app',
  vite: {
    plugins: [tailwindcss()],
  },
});
