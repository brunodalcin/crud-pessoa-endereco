package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"strconv"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/cep"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/job"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/person"
)

// statusClientClosed is the usual code for a request its client gave up on.
const statusClientClosed = 499

// problem is an RFC 9457 error response. Title is ready to show to the user.
type problem struct {
	Status int                 `json:"status"`
	Title  string              `json:"title"`
	Fields []person.FieldError `json:"fields,omitempty"`
}

func (p problem) Error() string { return p.Title }

// handle adapts a handler that returns an error. Such a handler must not have
// written anything to the response when it returns one.
func handle(fn func(http.ResponseWriter, *http.Request) error) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		err := fn(w, r)
		if err == nil {
			return
		}
		if errors.Is(err, context.Canceled) && r.Context().Err() != nil {
			w.WriteHeader(statusClientClosed) // nobody is listening: this is for the log
			return
		}
		writeProblem(w, toProblem(r, err))
	}
}

// toProblem is the only place where domain errors become HTTP statuses.
func toProblem(r *http.Request, err error) problem {
	if known, ok := errors.AsType[problem](err); ok {
		return known
	}
	if invalid, ok := errors.AsType[person.ValidationError](err); ok {
		return problem{Status: http.StatusUnprocessableEntity, Title: "Revise os campos destacados.", Fields: invalid}
	}
	if _, ok := errors.AsType[*http.MaxBytesError](err); ok {
		return problem{Status: http.StatusRequestEntityTooLarge, Title: "O conteúdo enviado é grande demais."}
	}
	switch {
	case errors.Is(err, person.ErrNotFound):
		return problem{Status: http.StatusNotFound, Title: "Pessoa não encontrada."}
	case errors.Is(err, person.ErrDuplicateDocument):
		return problem{Status: http.StatusConflict, Title: "Já existe uma pessoa com este documento.",
			Fields: []person.FieldError{{Field: "document", Message: "Documento já cadastrado."}}}
	case errors.Is(err, job.ErrNotFound):
		return problem{Status: http.StatusNotFound, Title: "Tarefa não encontrada."}
	case errors.Is(err, job.ErrBusy):
		return problem{Status: http.StatusConflict, Title: "Já existe uma tarefa deste tipo em andamento."}
	case errors.Is(err, job.ErrNotRunning):
		return problem{Status: http.StatusConflict, Title: "Esta tarefa já terminou."}
	case errors.Is(err, cep.ErrNotFound):
		return problem{Status: http.StatusNotFound, Title: "CEP não encontrado."}
	case errors.Is(err, cep.ErrUnavailable):
		return problem{Status: http.StatusBadGateway, Title: "O ViaCEP não respondeu. O endereço pode ser completado depois."}
	}
	slog.Error("request failed", "method", r.Method, "path", r.URL.Path, "error", err)
	return problem{Status: http.StatusInternalServerError, Title: "Ocorreu um erro inesperado."}
}

func writeProblem(w http.ResponseWriter, p problem) {
	w.Header().Set("Content-Type", "application/problem+json")
	w.WriteHeader(p.Status)
	encode(w, p)
}

func writeJSON(w http.ResponseWriter, status int, body any) error {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	encode(w, body)
	return nil
}

func encode(w http.ResponseWriter, body any) {
	if err := json.NewEncoder(w).Encode(body); err != nil {
		slog.Warn("could not write the response", "error", err)
	}
}

func readJSON(w http.ResponseWriter, r *http.Request, target any) error {
	decoder := json.NewDecoder(http.MaxBytesReader(w, r.Body, maxBodySize))
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(target); err != nil {
		if _, tooLarge := errors.AsType[*http.MaxBytesError](err); tooLarge {
			return err
		}
		return problem{Status: http.StatusBadRequest, Title: "JSON inválido."}
	}
	return nil
}

func pathID(r *http.Request) (int64, error) {
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || id <= 0 {
		return 0, problem{Status: http.StatusBadRequest, Title: "Identificador inválido."}
	}
	return id, nil
}

func queryInt(r *http.Request, name string, fallback int) (int, error) {
	value := r.URL.Query().Get(name)
	if value == "" {
		return fallback, nil
	}
	number, err := strconv.ParseInt(value, 10, 32)
	if err != nil || number <= 0 {
		return 0, problem{Status: http.StatusBadRequest, Title: "Parâmetro inválido: " + name + "."}
	}
	return int(number), nil
}
