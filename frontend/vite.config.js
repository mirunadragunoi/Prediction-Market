import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

// polling pt ca proiectul e pe /mnt/c si altfel nu vede modificarile
export default defineConfig({
  plugins: [react()],
  server: {
    watch: { usePolling: true },
  },
})
