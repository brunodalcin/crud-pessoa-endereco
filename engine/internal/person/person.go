// Package person holds the rules and the persistence of registered people.
package person

import (
	"errors"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"golang.org/x/text/runes"
	"golang.org/x/text/transform"
	"golang.org/x/text/unicode/norm"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/cep"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/document"
)

const (
	maxNameLength   = 100
	maxDetailLength = 100
	dateLayout      = time.DateOnly
)

// Type tells individuals from companies.
type Type string

const (
	Individual Type = "individual"
	Company    Type = "company"
)

var (
	ErrNotFound          = errors.New("person not found")
	ErrDuplicateDocument = errors.New("document already registered")
)

// Person is a registered individual or company with its single address.
type Person struct {
	ID           int64   `json:"id"`
	Type         Type    `json:"type"`
	Document     string  `json:"document"`
	FirstName    string  `json:"firstName"`
	LastName     string  `json:"lastName"`
	RegisteredOn string  `json:"registeredOn"`
	Address      Address `json:"address"`
}

// Address combines what the user typed with what the CEP lookup found.
type Address struct {
	PostalCode string     `json:"postalCode"`
	Number     string     `json:"number"`
	Complement string     `json:"complement"`
	Street     string     `json:"street"`
	District   string     `json:"district"`
	City       string     `json:"city"`
	State      string     `json:"state"`
	Status     cep.Status `json:"status"`
}

// Input is what a user or an import line provides.
type Input struct {
	Type         Type         `json:"type"`
	Document     string       `json:"document"`
	FirstName    string       `json:"firstName"`
	LastName     string       `json:"lastName"`
	RegisteredOn string       `json:"registeredOn"`
	Address      AddressInput `json:"address"`
}

// AddressInput has no city, state or status: those only come from the CEP.
type AddressInput struct {
	PostalCode string `json:"postalCode"`
	Number     string `json:"number"`
	Complement string `json:"complement"`
	Street     string `json:"street"`
	District   string `json:"district"`
}

// FieldError explains, in the user's language, what is wrong with one field.
type FieldError struct {
	Field   string `json:"field"`
	Message string `json:"message"`
}

// ValidationError lists every invalid field at once.
type ValidationError []FieldError

func (e ValidationError) Error() string {
	messages := make([]string, len(e))
	for i, field := range e {
		messages[i] = field.Message
	}
	return strings.Join(messages, " ")
}

// Normalize returns a clean copy of the input, or a ValidationError.
func (in Input) Normalize(today time.Time) (Input, error) {
	var problems ValidationError
	reject := func(field, message string) {
		problems = append(problems, FieldError{Field: field, Message: message})
	}

	in.Document = document.Normalize(in.Document)
	switch in.Type {
	case Individual:
		if !document.ValidCPF(in.Document) {
			reject("document", "CPF inválido.")
		}
	case Company:
		if !document.ValidCNPJ(in.Document) {
			reject("document", "CNPJ inválido.")
		}
	default:
		reject("type", "Tipo de pessoa inválido.")
	}

	in.FirstName = collapseSpaces(in.FirstName)
	in.LastName = collapseSpaces(in.LastName)
	checkName := func(field, label, value string) {
		switch {
		case value == "":
			reject(field, label+" é obrigatório.")
		case utf8.RuneCountInString(value) > maxNameLength:
			reject(field, label+" deve ter no máximo 100 caracteres.")
		}
	}
	checkName("firstName", "Primeiro nome", in.FirstName)
	checkName("lastName", "Segundo nome", in.LastName)

	if in.RegisteredOn == "" {
		in.RegisteredOn = today.Format(dateLayout)
	} else if _, err := time.Parse(dateLayout, in.RegisteredOn); err != nil {
		reject("registeredOn", "Data de registro inválida.")
	} else if in.RegisteredOn > today.Format(dateLayout) { // the layout sorts as text
		reject("registeredOn", "Data de registro não pode ser no futuro.")
	}

	if code, ok := cep.Normalize(in.Address.PostalCode); ok {
		in.Address.PostalCode = code
	} else {
		reject("address.postalCode", "CEP inválido: informe 8 dígitos.")
	}
	details := []struct {
		field string
		value *string
	}{
		{"address.number", &in.Address.Number},
		{"address.complement", &in.Address.Complement},
		{"address.street", &in.Address.Street},
		{"address.district", &in.Address.District},
	}
	for _, detail := range details {
		*detail.value = collapseSpaces(*detail.value)
		if utf8.RuneCountInString(*detail.value) > maxDetailLength {
			reject(detail.field, "Use no máximo 100 caracteres.")
		}
	}

	if len(problems) > 0 {
		return Input{}, problems
	}
	return in, nil
}

func collapseSpaces(value string) string {
	return strings.Join(strings.Fields(value), " ")
}

// searchKey folds case and accents, so searches do not depend on either.
func searchKey(value string) string {
	stripAccents := transform.Chain(norm.NFD, runes.Remove(runes.In(unicode.Mn)), norm.NFC)
	folded, _, err := transform.String(stripAccents, value)
	if err != nil {
		folded = value
	}
	return strings.ToLower(collapseSpaces(folded))
}
