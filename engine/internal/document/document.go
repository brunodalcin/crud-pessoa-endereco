// Package document validates and normalizes the Brazilian taxpayer documents:
// CPF (individuals) and CNPJ (companies), including the alphanumeric CNPJ
// format adopted in 2026.
package document

import "strings"

const (
	cpfLength  = 11
	cnpjLength = 14
)

var (
	cpfFirstWeights   = []int{10, 9, 8, 7, 6, 5, 4, 3, 2}
	cpfSecondWeights  = []int{11, 10, 9, 8, 7, 6, 5, 4, 3, 2}
	cnpjFirstWeights  = []int{5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2}
	cnpjSecondWeights = []int{6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2}
)

var punctuation = strings.NewReplacer(".", "", "-", "", "/", "", " ", "")

// Normalize strips the usual punctuation and upper-cases letters. Any other
// character is kept, so that validation can reject it.
func Normalize(value string) string {
	return strings.ToUpper(punctuation.Replace(strings.TrimSpace(value)))
}

// ValidCPF reports whether a normalized value is a well-formed CPF.
func ValidCPF(value string) bool {
	return len(value) == cpfLength &&
		allDigits(value) &&
		!repeated(value) &&
		checkDigit(value, cpfFirstWeights) == value[9] &&
		checkDigit(value, cpfSecondWeights) == value[10]
}

// ValidCNPJ reports whether a normalized value is a well-formed CNPJ. The first
// twelve positions accept letters; the two check digits are always numeric.
func ValidCNPJ(value string) bool {
	return len(value) == cnpjLength &&
		alphanumeric(value[:12]) &&
		allDigits(value[12:]) &&
		!repeated(value) &&
		checkDigit(value, cnpjFirstWeights) == value[12] &&
		checkDigit(value, cnpjSecondWeights) == value[13]
}

// CPF appends the two check digits to a nine-digit base.
func CPF(base string) string {
	base += string(checkDigit(base, cpfFirstWeights))
	return base + string(checkDigit(base, cpfSecondWeights))
}

// CNPJ appends the two check digits to a twelve-character base.
func CNPJ(base string) string {
	base += string(checkDigit(base, cnpjFirstWeights))
	return base + string(checkDigit(base, cnpjSecondWeights))
}

// checkDigit runs the modulo-11 algorithm. A character is worth its ASCII code
// minus 48, which keeps digits at face value and gives letters 17 onwards.
func checkDigit(value string, weights []int) byte {
	sum := 0
	for i, weight := range weights {
		sum += int(value[i]-'0') * weight
	}
	if rest := sum % 11; rest >= 2 {
		return byte('0' + 11 - rest)
	}
	return '0'
}

func allDigits(value string) bool {
	for i := range len(value) {
		if value[i] < '0' || value[i] > '9' {
			return false
		}
	}
	return true
}

func alphanumeric(value string) bool {
	for i := range len(value) {
		c := value[i]
		if (c < '0' || c > '9') && (c < 'A' || c > 'Z') {
			return false
		}
	}
	return true
}

func repeated(value string) bool {
	return strings.Count(value, value[:1]) == len(value)
}
