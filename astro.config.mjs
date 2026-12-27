import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';

export default defineConfig({
  site: 'https://app2it.com',
  trailingSlash: 'always',
  integrations: [
    starlight({
      title: 'app2it docs',
      description: 'Guides for app2it, the production home for AI-built internal tools.',
      disable404Route: true,
      head: [
        {
          tag: 'script',
          attrs: {
            type: 'module',
            src: 'https://static.cloudflareinsights.com/beacon.min.js',
            'data-cf-beacon': '{"token": "bb94850de0904b3c807dc6f14a1a56a0"}',
          },
        },
        {
          // Wide code blocks scroll sideways, so keyboard users must be able to focus them.
          tag: 'script',
          attrs: { type: 'module' },
          content: "document.querySelectorAll('pre').forEach((block) => { block.tabIndex = 0; });",
        },
      ],
      customCss: ['./src/styles/docs.css'],
      social: [{ icon: 'github', label: 'GitHub', href: 'https://github.com/app2it/app2it' }],
      sidebar: [
        { label: 'Start here', items: [{ label: 'Overview', slug: 'docs' }] },
        { label: 'Evaluate', items: [{ autogenerate: { directory: 'docs/evaluate' } }] },
        { label: 'Security', items: [{ autogenerate: { directory: 'docs/security' } }] },
        { label: 'Users', items: [{ autogenerate: { directory: 'docs/users' } }] },
        { label: 'Administrators', items: [{ autogenerate: { directory: 'docs/administrators' } }] },
      ],
    }),
  ],
});
