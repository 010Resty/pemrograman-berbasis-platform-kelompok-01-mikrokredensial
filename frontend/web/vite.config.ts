import adapter from '@sveltejs/adapter-vercel';
import { sveltekit } from '@sveltejs/kit/vite';
import { defineConfig } from 'vite';
import tailwindcss from '@tailwindcss/vite';

export default defineConfig({
	// Kunci port dev di 5173: bila sudah terpakai, gagal keras (strictPort) alih-alih
	// diam-diam pindah ke 5174 — port lain mematahkan CORS/origin di backend.
	server: {
		port: 5173,
		strictPort: true
	},
	plugins: [
		tailwindcss(),

		sveltekit({
			compilerOptions: {
				runes: ({ filename }) =>
					filename.split(/[/\\]/).includes('node_modules')
						? undefined
						: true
			},
			adapter: adapter({ runtime: 'nodejs22.x' })
		})
	]
});