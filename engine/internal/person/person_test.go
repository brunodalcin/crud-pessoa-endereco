package person

import (
	"errors"
	"slices"
	"strings"
	"testing"
	"time"
)

var today = time.Date(2026, 1, 31, 0, 0, 0, 0, time.UTC)

func validInput() Input {
	return Input{
		Type: Individual, Document: "529.982.247-25", FirstName: "  João ", LastName: "da   Silva",
		Address: AddressInput{PostalCode: "01001-000"},
	}
}

func TestNormalizeCleansTheInput(t *testing.T) {
	got, err := validInput().Normalize(today)
	if err != nil {
		t.Fatal(err)
	}
	want := Input{
		Type: Individual, Document: "52998224725", FirstName: "João", LastName: "da Silva",
		RegisteredOn: "2026-01-31", Address: AddressInput{PostalCode: "01001000"},
	}
	if got != want {
		t.Errorf("got  %+v\nwant %+v", got, want)
	}
}

func TestNormalizeReportsTheInvalidField(t *testing.T) {
	tests := map[string]struct {
		change func(*Input)
		field  string
	}{
		"unknown type":        {func(in *Input) { in.Type = "robot" }, "type"},
		"CNPJ of a person":    {func(in *Input) { in.Document = "11222333000181" }, "document"},
		"CPF of a company":    {func(in *Input) { in.Type = Company }, "document"},
		"blank first name":    {func(in *Input) { in.FirstName = "  " }, "firstName"},
		"long last name":      {func(in *Input) { in.LastName = strings.Repeat("ã", 101) }, "lastName"},
		"impossible date":     {func(in *Input) { in.RegisteredOn = "2026-02-30" }, "registeredOn"},
		"future date":         {func(in *Input) { in.RegisteredOn = "2026-02-01" }, "registeredOn"},
		"short CEP":           {func(in *Input) { in.Address.PostalCode = "1001000" }, "address.postalCode"},
		"long address number": {func(in *Input) { in.Address.Number = strings.Repeat("9", 101) }, "address.number"},
	}
	for name, test := range tests {
		t.Run(name, func(t *testing.T) {
			in := validInput()
			test.change(&in)
			_, err := in.Normalize(today)
			problems, ok := errors.AsType[ValidationError](err)
			if !ok || len(problems) != 1 || problems[0].Field != test.field {
				t.Errorf("err = %#v, want only %s", err, test.field)
			}
		})
	}
}

func TestNormalizeReportsEveryFieldAtOnce(t *testing.T) {
	_, err := Input{Type: Individual}.Normalize(today)
	problems, _ := errors.AsType[ValidationError](err)
	var fields []string
	for _, problem := range problems {
		fields = append(fields, problem.Field)
	}
	if want := []string{"document", "firstName", "lastName", "address.postalCode"}; !slices.Equal(fields, want) {
		t.Errorf("fields = %v, want %v", fields, want)
	}
}
