// Command gensample writes the sample file with 50,000 fictional people. Names
// and documents are random; the seed is fixed, so the output is reproducible.
package main

import (
	"compress/gzip"
	"fmt"
	"io"
	"log"
	"math/rand/v2"
	"os"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/document"
)

const (
	lines        = 50_000
	companyShare = 0.15
	errorShare   = 0.012
	letters      = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
)

var (
	firstNames = []string{"Aline", "Amanda", "Ana", "André", "Antônio", "Beatriz", "Bianca", "Bruna", "Camila",
		"Carla", "Carlos", "Cecília", "Cristina", "Daniel", "Eduardo", "Felipe", "Fernanda", "Flávia", "Francisco",
		"Gabriel", "Gustavo", "Helena", "Isabela", "João", "José", "Juliana", "Larissa", "Letícia", "Lucas",
		"Luciana", "Luís", "Marcos", "Maria", "Mariana", "Márcia", "Patrícia", "Paulo", "Pedro", "Rafael", "Renata",
		"Rodrigo", "Sabrina", "Sérgio", "Tatiane", "Vanessa", "Vinícius"}
	lastNames = []string{"Almeida", "Araújo", "Barbosa", "Campos", "Cardoso", "Carvalho", "Castro", "Cavalcanti",
		"Correia", "Costa", "Dias", "Ferreira", "Freitas", "Gomes", "Gonçalves", "Lima", "Magalhães", "Martins",
		"Melo", "Mendes", "Monteiro", "Moreira", "Nunes", "Oliveira", "Pereira", "Ribeiro", "Rodrigues", "Santos",
		"Silva", "Souza", "Teixeira", "Vieira"}
	businesses = []string{"Padaria", "Mercado", "Oficina", "Livraria", "Farmácia", "Papelaria", "Transportadora",
		"Construtora", "Confecções", "Restaurante", "Clínica", "Gráfica"}
	businessNames = []string{"Boa Vista", "Central", "Horizonte", "Ipê Amarelo", "Nova Era", "Primavera", "Santa Rita",
		"São Jorge", "Sol Nascente", "Três Irmãos", "União", "Vale Verde"}
	// Weighted, so that the chart of states is not flat. 99999999 does not exist.
	postalCodes = []struct {
		code   string
		weight int
	}{
		{"01001000", 18}, {"01310930", 14}, {"20040002", 15}, {"30140071", 13}, {"40020000", 10},
		{"50030000", 8}, {"70040900", 7}, {"80010000", 6}, {"90010150", 5}, {"88010000", 3}, {"99999999", 1},
	}
)

func main() {
	file, err := os.Create("people.csv.gz") // go generate runs in internal/sample
	if err != nil {
		log.Fatal(err)
	}
	compressed, err := gzip.NewWriterLevel(file, gzip.BestCompression)
	if err != nil {
		log.Fatal(err)
	}
	if err := write(compressed); err != nil {
		log.Fatal(err)
	}
	if err := compressed.Close(); err != nil {
		log.Fatal(err)
	}
	if err := file.Close(); err != nil {
		log.Fatal(err)
	}
}

func write(out io.Writer) error {
	random := rand.New(rand.NewPCG(2026, 1))
	if _, err := fmt.Fprintln(out, "tipo;documento;primeiro_nome;segundo_nome;cep"); err != nil {
		return err
	}
	previous := ""
	for range lines {
		fields := person(random)
		if previous != "" && random.Float64() < errorShare {
			spoil(random, &fields, previous)
		}
		previous = fields[1]
		if _, err := fmt.Fprintf(out, "%s;%s;%s;%s;%s\n", fields[0], fields[1], fields[2], fields[3], fields[4]); err != nil {
			return err
		}
	}
	return nil
}

func person(random *rand.Rand) [5]string {
	if random.Float64() < companyShare {
		base := make([]byte, 0, 12)
		for range 8 {
			base = append(base, letters[random.IntN(len(letters))])
		}
		return [5]string{"1", document.CNPJ(string(base) + "0001"),
			pick(random, businesses), pick(random, businessNames), postalCode(random)}
	}
	return [5]string{"0", document.CPF(fmt.Sprintf("%09d", random.IntN(1_000_000_000))),
		pick(random, firstNames), pick(random, lastNames), postalCode(random)}
}

func spoil(random *rand.Rand, fields *[5]string, previous string) {
	switch random.IntN(4) {
	case 0: // wrong check digit
		last := len(fields[1]) - 1
		fields[1] = fields[1][:last] + string('0'+(fields[1][last]-'0'+1)%10)
	case 1:
		fields[3] = ""
	case 2: // leading zero lost in a spreadsheet
		fields[4] = fields[4][1:]
	case 3: // duplicate of the line above
		fields[1] = previous
		fields[0] = "0"
		if len(previous) == 14 {
			fields[0] = "1"
		}
	}
}

func postalCode(random *rand.Rand) string {
	total := 0
	for _, option := range postalCodes {
		total += option.weight
	}
	target := random.IntN(total)
	for _, option := range postalCodes {
		if target -= option.weight; target < 0 {
			return option.code
		}
	}
	panic("unreachable")
}

func pick(random *rand.Rand, options []string) string {
	return options[random.IntN(len(options))]
}
