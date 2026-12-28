import { type ReactNode, useEffect, useMemo, useState } from 'react';
import { ApiError } from '../api/client';
import { type Notify, ToastContext } from './toast-context';

const DURATION = 5000;

interface Toast {
  id: number;
  message: string;
  tone: 'good' | 'critical';
}

export function ToastProvider({ children }: { children: ReactNode }) {
  const [toast, setToast] = useState<Toast>();

  useEffect(() => {
    if (!toast) return;
    const timer = setTimeout(() => setToast(undefined), DURATION);
    return () => clearTimeout(timer);
  }, [toast]);

  const notify = useMemo<Notify>(() => {
    const show = (message: string, tone: Toast['tone']) =>
      setToast((previous) => ({ id: (previous?.id ?? 0) + 1, message, tone }));
    return {
      success: (message) => show(message, 'good'),
      failure: (message) => show(message, 'critical'),
      error: (error) =>
        show(error instanceof ApiError ? error.message : 'Não foi possível concluir a operação.', 'critical'),
    };
  }, []);

  return (
    <ToastContext value={notify}>
      {children}
      <div className="toasts" role="status">
        {toast && (
          <p key={toast.id} className={`toast ${toast.tone}`}>
            {toast.message}
          </p>
        )}
      </div>
    </ToastContext>
  );
}
