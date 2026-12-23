import type { DesktopApi } from '../../shared/desktop';

declare global {
  interface Window {
    desktop: DesktopApi;
  }
}

/** Read on every use, so that tests can replace it. */
export const desktop = (): DesktopApi => window.desktop;
