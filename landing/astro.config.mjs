import { defineConfig } from 'astro/config';
import tailwindcss from '@tailwindcss/vite';

export default defineConfig({
  site: 'https://berightbeside.pages.dev',
  vite: {
    plugins: [tailwindcss()],
  },
});
