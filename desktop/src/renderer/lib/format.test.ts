import { expect, test } from 'vitest';
import { formatDate, formatDocument, formatPostalCode } from './format';

test.each([
  ['52998224725', 'individual', '529.982.247-25'],
  ['5299', 'individual', '529.9'],
  ['529.982.247-259', 'individual', '529.982.247-25'],
  ['12abc34501de35', 'company', '12.ABC.345/01DE-35'],
  ['', 'company', ''],
] as const)('punctuates document %s', (value, type, expected) => {
  expect(formatDocument(value, type)).toBe(expected);
});

test('punctuates a CEP while it is typed', () => {
  expect(['010', '01001', '010010', '01001-0009'].map(formatPostalCode)).toEqual(['010', '01001', '01001-0', '01001-000']);
});

test('formats a date without shifting it to another day', () => {
  expect(formatDate('2026-01-31')).toBe('31/01/2026');
});
