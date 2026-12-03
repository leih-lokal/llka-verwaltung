// unplugin-icons/types/ember exports an undeclared name for `~icons/*`
// (unplugin-icons 22.5), which types every icon as an error.
declare module '~icons/*' {
  import type { ComponentLike } from '@glint/template';

  const IconComponent: ComponentLike<{ Element: SVGElement }>;
  export default IconComponent;
}

/** The version from package.json, set by vite.config.mjs. */
declare const __APP_VERSION__: string;
