import { type ReactNode, type SubmitEvent, useId, useRef, useState } from 'react';
import { ApiError } from '../api/client';
import { usePostalCode, useSavePerson } from '../api/queries';
import type { Person, PersonInput } from '../api/types';
import { Dialog } from '../components/Dialog';
import { useToast } from '../components/toast-context';
import { formatDocument, formatPostalCode, onlyDigits } from '../lib/format';

const today = () => new Date().toLocaleDateString('sv-SE'); // yyyy-mm-dd, local time

const emptyInput = (): PersonInput => ({
  type: 'individual',
  document: '',
  firstName: '',
  lastName: '',
  registeredOn: today(),
  address: { postalCode: '', number: '', complement: '', street: '', district: '' },
});

/** Keeps only what can be edited: the engine refuses unknown fields. */
function toInput({ type, document, firstName, lastName, registeredOn, address }: Person): PersonInput {
  const { postalCode, number, complement, street, district } = address;
  return {
    type,
    document,
    firstName,
    lastName,
    registeredOn,
    address: { postalCode, number, complement, street, district },
  };
}

interface PersonFormProps {
  /** Omitted to register a new person. */
  person: Person | undefined;
  onClose: () => void;
}

export function PersonForm({ person, onClose }: PersonFormProps) {
  const [input, setInput] = useState(() => (person ? toInput(person) : emptyInput()));
  const save = useSavePerson();
  const toast = useToast();

  const digits = onlyDigits(input.address.postalCode);
  const lookup = usePostalCode(digits);
  const location = digits.length === 8 ? lookup.data : undefined;

  const set = (changes: Partial<PersonInput>) => setInput((current) => ({ ...current, ...changes }));
  const setAddress = (changes: Partial<PersonInput['address']>) =>
    setInput((current) => ({ ...current, address: { ...current.address, ...changes } }));

  // Until it is edited, the street on screen is the one of the saved CEP.
  const changePostalCode = (postalCode: string) =>
    setInput((current) => {
      const address = { ...current.address, postalCode };
      const saved = person?.address;
      if (saved) {
        const same = onlyDigits(postalCode) === saved.postalCode;
        for (const part of ['street', 'district'] as const) {
          if (!same && address[part] === saved[part]) address[part] = '';
          if (same && address[part] === '') address[part] = saved[part];
        }
      }
      return { ...current, address };
    });

  // A double click submits twice before the button is disabled. After a success
  // the form closes, so only an error allows another attempt.
  const submitting = useRef(false);
  const errors = save.error instanceof ApiError ? save.error.fields : {};
  const submit = (event: SubmitEvent) => {
    event.preventDefault();
    if (submitting.current) return;
    submitting.current = true;
    // The mask hides what does not fit, so send what is on the screen. The rest
    // is kept until then: a CNPJ pasted as a CPF survives the change of type.
    const shown = { ...input, document: formatDocument(input.document, input.type) };
    save.mutate(
      { id: person?.id, input: shown },
      {
        onSuccess: () => {
          toast.success(person ? 'Alterações salvas.' : 'Pessoa cadastrada.');
          onClose();
        },
        onError: (error) => {
          submitting.current = false;
          if (!(error instanceof ApiError) || Object.keys(error.fields).length === 0) toast.error(error);
        },
      },
    );
  };

  return (
    <Dialog title={person ? 'Editar pessoa' : 'Nova pessoa'} onClose={onClose}>
      {/* The engine is the only judge of what is valid, hence noValidate. */}
      <form className="form" noValidate onSubmit={submit}>
        <fieldset className="choice wide">
          <legend>Tipo</legend>
          {(['individual', 'company'] as const).map((type) => (
            <label key={type}>
              <input
                type="radio"
                name="type"
                checked={input.type === type}
                onChange={() => set({ type, document: formatDocument(input.document, type) })}
              />
              {type === 'individual' ? 'Física' : 'Jurídica'}
            </label>
          ))}
        </fieldset>
        <Field label={input.type === 'individual' ? 'CPF' : 'CNPJ'} error={errors.document}>
          {(props) => (
            <input
              {...props}
              autoFocus
              value={formatDocument(input.document, input.type)}
              onChange={(e) => set({ document: e.target.value })}
            />
          )}
        </Field>
        <Field label="Data de registro" error={errors.registeredOn}>
          {(props) => (
            <input
              {...props}
              type="date"
              value={input.registeredOn}
              onChange={(e) => set({ registeredOn: e.target.value })}
            />
          )}
        </Field>
        <Field label="Primeiro nome" error={errors.firstName}>
          {(props) => <input {...props} value={input.firstName} onChange={(e) => set({ firstName: e.target.value })} />}
        </Field>
        <Field label="Segundo nome" error={errors.lastName}>
          {(props) => <input {...props} value={input.lastName} onChange={(e) => set({ lastName: e.target.value })} />}
        </Field>

        <Field label="CEP" error={errors['address.postalCode']}>
          {(props) => (
            <input
              {...props}
              inputMode="numeric"
              value={formatPostalCode(input.address.postalCode)}
              onChange={(e) => changePostalCode(formatPostalCode(e.target.value))}
            />
          )}
        </Field>
        <p className="lookup" role="status">
          {lookup.isFetching && 'Consultando CEP…'}
          {location && `${location.city}/${location.state}`}
          {!lookup.isFetching && lookup.error?.message}
        </p>
        <Field label="Logradouro" error={errors['address.street']}>
          {(props) => (
            <input
              {...props}
              readOnly={Boolean(location?.street)}
              value={location?.street ? location.street : input.address.street}
              onChange={(e) => setAddress({ street: e.target.value })}
            />
          )}
        </Field>
        <Field label="Bairro" error={errors['address.district']}>
          {(props) => (
            <input
              {...props}
              readOnly={Boolean(location?.district)}
              value={location?.district ? location.district : input.address.district}
              onChange={(e) => setAddress({ district: e.target.value })}
            />
          )}
        </Field>
        <Field label="Número" error={errors['address.number']}>
          {(props) => (
            <input {...props} value={input.address.number} onChange={(e) => setAddress({ number: e.target.value })} />
          )}
        </Field>
        <Field label="Complemento" error={errors['address.complement']}>
          {(props) => (
            <input
              {...props}
              value={input.address.complement}
              onChange={(e) => setAddress({ complement: e.target.value })}
            />
          )}
        </Field>

        <div className="actions wide">
          <button type="button" onClick={onClose}>
            Cancelar
          </button>
          <button type="submit" className="primary" disabled={save.isPending}>
            Salvar
          </button>
        </div>
      </form>
    </Dialog>
  );
}

interface FieldProps {
  label: string;
  error: string | undefined;
  children: (props: { id: string; 'aria-invalid': boolean; 'aria-describedby': string | undefined }) => ReactNode;
}

function Field({ label, error, children }: FieldProps) {
  const id = useId();
  const errorId = `${id}-error`;
  return (
    <div className="field">
      <label htmlFor={id}>{label}</label>
      {children({ id, 'aria-invalid': error !== undefined, 'aria-describedby': error ? errorId : undefined })}
      {error && (
        <p id={errorId} className="field-error">
          {error}
        </p>
      )}
    </div>
  );
}
