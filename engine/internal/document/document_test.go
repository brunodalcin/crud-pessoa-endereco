package document

import "testing"

func TestValidCPF(t *testing.T) {
	tests := map[string]bool{
		"529.982.247-25": true,
		"12345678909":    true,
		"12345678900":    false, // wrong check digits
		"11111111111":    false, // passes modulo 11, but is reserved
		"5299822472":     false,
		"529982247AB":    false,
		"":               false,
	}
	for input, want := range tests {
		if got := ValidCPF(Normalize(input)); got != want {
			t.Errorf("ValidCPF(%q) = %v, want %v", input, got, want)
		}
	}
}

func TestValidCNPJ(t *testing.T) {
	tests := map[string]bool{
		"11.222.333/0001-81": true,
		"12.ABC.345/01DE-35": true, // example published by Receita Federal
		"12.abc.345/01de-35": true,
		"11222333000199":     false,
		"12ABC34501DE36":     false,
		"12ABC34501DEAB":     false, // check digits must be numeric
		"00000000000000":     false,
		"12ÇBC34501DE35":     false,
		"":                   false,
	}
	for input, want := range tests {
		if got := ValidCNPJ(Normalize(input)); got != want {
			t.Errorf("ValidCNPJ(%q) = %v, want %v", input, got, want)
		}
	}
}

func TestGeneratedDocumentsAreValid(t *testing.T) {
	if cpf := CPF("529982247"); cpf != "52998224725" {
		t.Errorf("CPF = %s", cpf)
	}
	if cnpj := CNPJ("12ABC34501DE"); cnpj != "12ABC34501DE35" {
		t.Errorf("CNPJ = %s", cnpj)
	}
}
