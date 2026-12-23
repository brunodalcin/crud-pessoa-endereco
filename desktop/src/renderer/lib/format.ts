const number = new Intl.NumberFormat('pt-BR');
const percent = new Intl.NumberFormat('pt-BR', { style: 'percent', maximumFractionDigits: 1 });
const dateTime = new Intl.DateTimeFormat('pt-BR', { dateStyle: 'short', timeStyle: 'short' });

export const formatNumber = (value: number) => number.format(value);
export const formatDateTime = (value: string) => dateTime.format(new Date(value));

export function formatShare(part: number, total: number): string {
  return percent.format(total === 0 ? 0 : part / total);
}

/** "2026-01-31" to "31/01/2026", without going through a time zone. */
export function formatDate(value: string): string {
  return value.split('-').reverse().join('/');
}

export function formatSize(bytes: number): string {
  const megabytes = bytes / 1024 / 1024;
  return `${megabytes.toLocaleString('pt-BR', { maximumFractionDigits: megabytes < 10 ? 1 : 0 })} MB`;
}

/** Punctuates a CPF or CNPJ, even while it is still being typed. */
export function formatDocument(value: string, type: 'individual' | 'company'): string {
  const characters = value.toUpperCase().replace(/[^0-9A-Z]/g, '');
  return type === 'individual'
    ? applyMask(characters, '###.###.###-##')
    : applyMask(characters, '##.###.###/####-##');
}

export function formatPostalCode(value: string): string {
  return applyMask(onlyDigits(value), '#####-###');
}

export function onlyDigits(value: string): string {
  return value.replace(/\D/g, '');
}

function applyMask(characters: string, mask: string): string {
  let result = '';
  let position = 0;
  for (const symbol of mask) {
    if (position === characters.length) break;
    result += symbol === '#' ? characters.charAt(position++) : symbol;
  }
  return result;
}
