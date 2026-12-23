package httpapi

import (
	"net/http"
	"strconv"
	"time"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/cep"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/person"
)

func (s *Server) listPersons(w http.ResponseWriter, r *http.Request) error {
	query := r.URL.Query()
	page, err := queryInt(r, "page", 1)
	if err != nil {
		return err
	}
	pageSize, err := queryInt(r, "pageSize", 0)
	if err != nil {
		return err
	}
	result, err := s.People.List(r.Context(), person.Filter{
		Search:     query.Get("search"),
		Type:       person.Type(query.Get("type")),
		Status:     cep.Status(query.Get("status")),
		State:      query.Get("state"),
		Sort:       query.Get("sort"),
		Descending: query.Get("order") == "desc",
		Page:       page,
		PageSize:   pageSize,
	})
	if err != nil {
		return err
	}
	return writeJSON(w, http.StatusOK, result)
}

func (s *Server) getPerson(w http.ResponseWriter, r *http.Request) error {
	id, err := pathID(r)
	if err != nil {
		return err
	}
	found, err := s.People.Get(r.Context(), id)
	if err != nil {
		return err
	}
	return writeJSON(w, http.StatusOK, found)
}

func (s *Server) createPerson(w http.ResponseWriter, r *http.Request) error {
	input, err := readPerson(w, r)
	if err != nil {
		return err
	}
	created, err := s.People.Create(r.Context(), input)
	if err != nil {
		return err
	}
	w.Header().Set("Location", "/api/v1/persons/"+strconv.FormatInt(created.ID, 10))
	return writeJSON(w, http.StatusCreated, created)
}

func (s *Server) updatePerson(w http.ResponseWriter, r *http.Request) error {
	id, err := pathID(r)
	if err != nil {
		return err
	}
	input, err := readPerson(w, r)
	if err != nil {
		return err
	}
	updated, err := s.People.Update(r.Context(), id, input)
	if err != nil {
		return err
	}
	return writeJSON(w, http.StatusOK, updated)
}

func (s *Server) deletePerson(w http.ResponseWriter, r *http.Request) error {
	id, err := pathID(r)
	if err != nil {
		return err
	}
	if err := s.People.Delete(r.Context(), id); err != nil {
		return err
	}
	w.WriteHeader(http.StatusNoContent)
	return nil
}

func (s *Server) lookupPostalCode(w http.ResponseWriter, r *http.Request) error {
	code, ok := cep.Normalize(r.PathValue("code"))
	if !ok {
		return problem{Status: http.StatusBadRequest, Title: "CEP inválido: informe 8 dígitos."}
	}
	location, err := s.PostalCodes.Lookup(r.Context(), code)
	if err != nil {
		return err
	}
	return writeJSON(w, http.StatusOK, location)
}

func readPerson(w http.ResponseWriter, r *http.Request) (person.Input, error) {
	var input person.Input
	if err := readJSON(w, r, &input); err != nil {
		return person.Input{}, err
	}
	return input.Normalize(time.Now())
}
