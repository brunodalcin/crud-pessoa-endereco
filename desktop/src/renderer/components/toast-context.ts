import { createContext, useContext } from 'react';

export interface Notify {
  success: (message: string) => void;
  error: (error: unknown) => void;
  failure: (message: string) => void;
}

export const ToastContext = createContext<Notify | null>(null);

export function useToast(): Notify {
  const notify = useContext(ToastContext);
  if (!notify) throw new Error('useToast needs a ToastProvider.');
  return notify;
}
