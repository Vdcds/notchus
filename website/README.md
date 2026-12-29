# Notchus v1.11 website

A static React and TypeScript site built with Vite. Run these commands in `website/` with Node.js 26 and npm.

```sh
npm ci
npm run dev
```

Run `npm run build` to type-check the site and produce `dist/`. Run `npm run preview` to serve that build locally. The output uses relative URLs and can be deployed at the root of a static host or in a subdirectory.

## Domain, Analytics, and Sitemap

The production site is configured for `https://notchus.site` (with `www.notchus.site` redirecting to the apex domain on Vercel). Vercel Web Analytics is integrated via `@vercel/analytics/react`, and `public/sitemap.xml` and `public/robots.txt` publish the sitemap for search indexing.

## GitHub Sponsors

The heart in the header and the footer button open a support panel. Visitors can always star the repository. On Vercel, opening the panel checks the public GitHub Sponsors listing for Vdcds through `api/sponsors.ts`. GitHub redirects unpublished listings, so the endpoint checks without following redirects. Vercel can cache a result for ten minutes. The sponsorship link appears automatically when the listing returns HTTP 200. No GitHub token is required.

A static host without the endpoint shows only the repository link. Use a Vercel deployment to test the live check.

## Playground

Home opens with playback, active threads and tasks. Open All tools to try the focus timer or mark a task complete. Select a mode in the wallpaper dock or use the notch toolbar. Select Idle and hover over the wings to preview Home. Clicking inside keeps it open. On a touch screen, tap the wings to open Home.

While the simulator is in view, Control–Option–N toggles Home and Control–Option–D toggles dictation. Escape collapses the notch when it has keyboard focus. The demo uses sample media, transcripts, desktops, and T3 activity. It does not play audio, access a microphone, launch apps, or change system settings.

## Assets

Geist, Instrument Serif and Caveat are bundled from Fontsource. Their licenses are in `public/licenses/`. See [ARTWORK.md](./ARTWORK.md) for the original image prompts.

## Motion and 3D

Scroll or use the chapter links to move from the idle notch to the optical assembly, the two live wings and the full laptop. Click the lens to look inside. Drag the laptop to rotate it. The sky selector changes the lighting and wallpaper. Try it live jumps to the interactive playground.

GSAP ScrollTrigger moves through two Three.js scenes on a shared WebGL context. The macro scene uses an illustrative Blender camera assembly, a procedural bezel, a moving wallpaper shader and 3D playback and quota indicators. The laptop scene projects the React simulator onto the display. With reduced motion or no WebGL, still renders of each chapter appear in the same order with ordinary scrolling. The playground remains interactive.

The production GLBs are checked in. The optional Blender build uses Python 3.13 and the Blender Python module. From the website directory, regenerate the models with the following commands.

```sh
python3.13 -m venv .test/blender
.test/blender/bin/pip install bpy==5.1.2
.test/blender/bin/python model/hardware.py
.test/blender/bin/python model/optics.py
```

The fallback image in `public/notebook.webp` is a transparent capture of the daylight model with its simulator screen.
