package httpapi_test

import (
	"bufio"
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/cep"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/httpapi"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/job"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/person"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/stats"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/storage"
)

const token = "secret"

// app is a whole engine: real HTTP, real SQLite file, fake ViaCEP.
type app struct {
	t           *testing.T
	url         string
	viaCEPDown  atomic.Bool
	viaCEPCalls atomic.Int32
}

func newApp(t *testing.T) *app {
	a := &app{t: t}
	viaCEP := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		a.viaCEPCalls.Add(1)
		switch {
		case a.viaCEPDown.Load():
			w.Write([]byte("maintenance page"))
		case strings.Contains(r.URL.Path, "99999999"):
			w.Write([]byte(`{"erro":"true"}`))
		case strings.Contains(r.URL.Path, "78000000"): // a single-CEP town
			w.Write([]byte(`{"localidade":"Pequena","uf":"MT","logradouro":"","bairro":""}`))
		default:
			w.Write([]byte(`{"localidade":"São Paulo","uf":"SP","logradouro":"Praça da Sé","bairro":"Sé"}`))
		}
	}))
	t.Cleanup(viaCEP.Close)

	db, err := storage.Open(t.Context(), filepath.Join(t.TempDir(), "test.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	jobs, err := job.NewManager(t.Context(), db)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(jobs.Close)
	api := &httpapi.Server{DB: db, People: person.NewStore(db), Jobs: jobs, Token: token,
		PostalCodes: cep.NewService(db, cep.NewViaCEP(viaCEP.URL))}
	server := httptest.NewServer(api.Handler())
	t.Cleanup(server.Close)
	a.url = server.URL + "/api/v1"
	return a
}

func (a *app) send(method, path, body string) *http.Response {
	a.t.Helper()
	request, err := http.NewRequestWithContext(a.t.Context(), method, a.url+path, strings.NewReader(body))
	if err != nil {
		a.t.Fatal(err)
	}
	request.Header.Set("Authorization", "Bearer "+token)
	response, err := http.DefaultClient.Do(request)
	if err != nil {
		a.t.Fatal(err)
	}
	a.t.Cleanup(func() { response.Body.Close() })
	return response
}

// call sends a request, checks the status and decodes the response.
func call[T any](a *app, method, path, body string, status int) (result T) {
	a.t.Helper()
	response := a.send(method, path, body)
	content, err := io.ReadAll(response.Body)
	if err != nil {
		a.t.Fatal(err)
	}
	if response.StatusCode != status {
		a.t.Fatalf("%s %s = %d, want %d: %s", method, path, response.StatusCode, status, content)
	}
	if len(content) > 0 {
		if err := json.Unmarshal(content, &result); err != nil {
			a.t.Fatalf("%s: %s", err, content)
		}
	}
	return result
}

func (a *app) wait(started job.Job) job.Job {
	a.t.Helper()
	for deadline := time.Now().Add(20 * time.Second); time.Now().Before(deadline); time.Sleep(5 * time.Millisecond) {
		if got := call[job.Job](a, "GET", fmt.Sprintf("/jobs/%d", started.ID), "", 200); got.Status != job.Running {
			return got
		}
	}
	a.t.Fatal("the job did not finish")
	return job.Job{}
}

func (a *app) importCSV(lines ...string) job.Job {
	a.t.Helper()
	return a.wait(call[job.Job](a, "POST", "/imports?fileName=test.csv", strings.Join(lines, "\n"), 202))
}

type problem struct {
	Title  string
	Fields []person.FieldError
}

type errorPage struct {
	Items []job.Error
	Total int
}

func personJSON(document, firstName, postalCode string) string {
	return fmt.Sprintf(`{"type":"individual","document":%q,"firstName":%q,"lastName":"Silva","registeredOn":"2026-01-02",
		"address":{"postalCode":%q,"number":"10","complement":"","street":"Rua Digitada","district":""}}`,
		document, firstName, postalCode)
}

const (
	cpf1 = "52998224725"
	cpf2 = "12345678909"
)

func TestEveryRouteNeedsTheToken(t *testing.T) {
	a := newApp(t)
	for _, header := range []string{"", "Bearer wrong", token} {
		request, _ := http.NewRequest("GET", a.url+"/persons", nil)
		request.Header.Set("Authorization", header)
		response, err := http.DefaultClient.Do(request)
		if err != nil {
			t.Fatal(err)
		}
		response.Body.Close()
		if response.StatusCode != http.StatusUnauthorized {
			t.Errorf("%q: status %d", header, response.StatusCode)
		}
	}
}

func TestPersonLifeCycle(t *testing.T) {
	a := newApp(t)
	created := call[person.Person](a, "POST", "/persons", personJSON("529.982.247-25", "João", "01001-000"), 201)
	if created.Document != cpf1 || created.Address.Status != cep.Pending || created.Address.Street != "Rua Digitada" {
		t.Fatalf("created %+v", created)
	}
	path := fmt.Sprintf("/persons/%d", created.ID)

	updated := call[person.Person](a, "PUT", path, personJSON(cpf2, "Maria", "20040002"), 200)
	if updated.FirstName != "Maria" || updated.Address.PostalCode != "20040002" {
		t.Errorf("updated %+v", updated)
	}
	if got := call[person.Person](a, "GET", path, "", 200); got != updated {
		t.Errorf("got %+v, want %+v", got, updated)
	}

	call[any](a, "DELETE", path, "", 204)
	call[problem](a, "GET", path, "", 404)
	call[problem](a, "PUT", path, personJSON(cpf2, "Maria", "20040002"), 404)
	call[problem](a, "DELETE", path, "", 404)
}

func TestInvalidPersonsAreRefused(t *testing.T) {
	a := newApp(t)
	call[person.Person](a, "POST", "/persons", personJSON(cpf1, "João", "01001000"), 201)
	second := call[person.Person](a, "POST", "/persons", personJSON(cpf2, "Maria", "01001000"), 201)

	got := call[problem](a, "POST", "/persons", personJSON("12345678900", "", "1"), 422)
	if len(got.Fields) != 3 {
		t.Errorf("fields = %+v", got.Fields)
	}
	duplicate := call[problem](a, "POST", "/persons", personJSON(cpf1, "Outro", "01001000"), 409)
	if len(duplicate.Fields) != 1 || duplicate.Fields[0].Field != "document" {
		t.Errorf("fields = %+v", duplicate.Fields)
	}
	call[problem](a, "PUT", fmt.Sprintf("/persons/%d", second.ID), personJSON(cpf1, "Maria", "01001000"), 409)
	call[problem](a, "POST", "/persons", "{", 400)
	call[problem](a, "GET", "/persons/abc", "", 400)
	call[problem](a, "GET", "/persons?page=0", "", 400)
	call[problem](a, "GET", "/nothing", "", 404)
}

func TestListFiltersSortsAndPaginates(t *testing.T) {
	a := newApp(t)
	a.importCSV(
		"0;52998224725;João;Araújo;01001000",
		"0;12345678909;Ana;Silva;99999999",
		"1;11222333000181;Padaria;São João;01001000",
	)
	a.wait(call[job.Job](a, "POST", "/postal-codes/resolve", "", 202))

	tests := map[string]string{
		"sort=name":                       "Ana João Padaria",
		"sort=name&order=desc":            "Padaria João Ana",
		"sort=name&pageSize=2&page=2":     "Padaria",
		"sort=name&search=joao":           "João Padaria",
		"search=ARAUJO+joão":              "João",
		"search=529.982":                  "João",
		"search=%25":                      "",
		"search=%22%27%29":                "",
		"search=%CC%81":                   "",
		"type=company":                    "Padaria",
		"status=not_found":                "Ana",
		"state=sp&type=individual":        "João",
		"sort=name;DROP+TABLE+persons;--": "Padaria Ana João",
	}
	for query, want := range tests {
		page := call[person.Page](a, "GET", "/persons?"+query, "", 200)
		names := make([]string, len(page.Items))
		for i, item := range page.Items {
			names[i] = item.FirstName
		}
		if got := strings.Join(names, " "); got != want {
			t.Errorf("%s: got %q, want %q", query, got, want)
		}
	}
	if page := call[person.Page](a, "GET", "/persons?pageSize=1", "", 200); page.Total != 3 || len(page.Items) != 1 {
		t.Errorf("page = %+v", page)
	}
}

func TestImportSavesValidLinesAndReportsTheOthers(t *testing.T) {
	a := newApp(t)
	got := a.importCSV(
		"\uFEFFtipo;documento;primeiro_nome;segundo_nome;cep",
		"0;529.982.247-25;João;Silva;01001-000",
		"",
		"0;12345678900;Errado;Silva;01001000",
		"0;52998224725;Repetido;Silva;01001000",
		"0;12345678909;Só três",
		`0;"12345678909;Aspas;Abertas;01001000`,
		"7;12345678909;Tipo;Errado;01001000",
		"1;12.ABC.345/01DE-35;\"Loja; Filial\";Centro;01001000\r",
	)
	if got.Status != job.Completed || got.Total != 7 || got.Processed != 7 || got.Succeeded != 2 || got.Rejected != 5 {
		t.Fatalf("job = %+v", got)
	}

	page := call[errorPage](a, "GET", fmt.Sprintf("/jobs/%d/errors", got.ID), "", 200)
	var lines []int
	for _, item := range page.Items {
		lines = append(lines, item.Line)
	}
	if fmt.Sprint(lines) != "[4 5 6 7 8]" || page.Items[0].Reason != "CPF inválido." ||
		page.Items[1].Reason != "Documento já cadastrado." {
		t.Errorf("errors = %+v", page.Items)
	}
	if found := call[person.Page](a, "GET", "/persons?search=filial", "", 200); found.Total != 1 {
		t.Errorf("the quoted name was not imported: %+v", found)
	}
}

func TestImportReadsWindows1252(t *testing.T) {
	a := newApp(t)
	a.importCSV("0;52998224725;Jo\xe3o;Concei\xe7\xe3o;01001000")
	if got := call[person.Page](a, "GET", "/persons", "", 200); got.Items[0].FirstName != "João" {
		t.Errorf("name = %q", got.Items[0].FirstName)
	}
}

func TestImportOfUselessFiles(t *testing.T) {
	a := newApp(t)
	if got := a.importCSV("tipo;documento;primeiro_nome;segundo_nome;cep", ""); got.Status != job.Failed || got.Message == "" {
		t.Errorf("empty: %+v", got)
	}
	if got := a.importCSV(strings.Repeat("x", 2<<20)); got.Status != job.Failed || got.Message == "" {
		t.Errorf("binary: %+v", got)
	}
}

func TestErrorReportIsSafeToOpenInASpreadsheet(t *testing.T) {
	a := newApp(t)
	got := a.importCSV("0;=cmd();João;Silva;01001000")
	body, _ := io.ReadAll(a.send("GET", fmt.Sprintf("/jobs/%d/errors.csv", got.ID), "").Body)
	if want := "\uFEFFlinha;valor;motivo\n1;'=cmd();CPF inválido.\n"; string(body) != want {
		t.Errorf("got %q, want %q", body, want)
	}
}

func TestSampleOf50ThousandPeople(t *testing.T) {
	if testing.Short() {
		t.Skip("too slow under the race detector")
	}
	a := newApp(t)
	got := a.wait(call[job.Job](a, "POST", "/imports/sample", "", 202))
	if got.Status != job.Completed || got.Total != 50_000 || got.Succeeded < 49_000 || got.Rejected < 400 {
		t.Fatalf("job = %+v", got)
	}
	call[problem](a, "POST", "/imports/sample", "", 409)

	a.wait(call[job.Job](a, "POST", "/postal-codes/resolve", "", 202))
	if calls := a.viaCEPCalls.Load(); calls != 11 {
		t.Errorf("%d requests to ViaCEP, want one per distinct CEP (11)", calls)
	}
	summary := call[stats.Summary](a, "GET", "/stats", "", 200)
	if summary.Total != got.Succeeded || summary.Individuals+summary.Companies != summary.Total ||
		summary.ByStatus[cep.Resolved]+summary.ByStatus[cep.NotFound] != summary.Total {
		t.Errorf("summary = %+v", summary)
	}
}

func TestResolvePostalCodes(t *testing.T) {
	a := newApp(t)
	a.importCSV(
		"0;52998224725;João;Silva;01001000",
		"0;12345678909;Ana;Silva;99999999",
		"1;11222333000181;Loja;Rural;78000000",
	)
	got := a.wait(call[job.Job](a, "POST", "/postal-codes/resolve", "", 202))
	if got.Status != job.Completed || got.Succeeded != 2 || got.Rejected != 1 {
		t.Fatalf("job = %+v", got)
	}

	// A CEP that does not exist is a final answer, so there is nothing left.
	calls := a.viaCEPCalls.Load()
	if again := a.wait(call[job.Job](a, "POST", "/postal-codes/resolve", "", 202)); again.Total != 0 {
		t.Errorf("second run = %+v", again)
	}
	if a.viaCEPCalls.Load() != calls {
		t.Error("the second run called ViaCEP again")
	}
}

func TestTypedStreetIsUsedOnlyWhenTheCEPHasNone(t *testing.T) {
	a := newApp(t)
	for postalCode, want := range map[string]string{"01001000": "Praça da Sé", "78000000": "Rua Digitada"} {
		call[cep.Location](a, "GET", "/postal-codes/"+postalCode, "", 200)
		document := map[string]string{"01001000": cpf1, "78000000": cpf2}[postalCode]
		got := call[person.Person](a, "POST", "/persons", personJSON(document, "João", postalCode), 201)
		if got.Address.Street != want || got.Address.Status != cep.Resolved {
			t.Errorf("%s: %+v", postalCode, got.Address)
		}
	}
}

func TestLookupUsesTheCacheAndSurvivesAnOutage(t *testing.T) {
	a := newApp(t)
	call[cep.Location](a, "GET", "/postal-codes/01001-000", "", 200)
	a.viaCEPDown.Store(true)
	if got := call[cep.Location](a, "GET", "/postal-codes/01001000", "", 200); got.State != "SP" {
		t.Errorf("cached = %+v", got)
	}
	call[problem](a, "GET", "/postal-codes/123", "", 400)
	call[problem](a, "GET", "/postal-codes/20040002", "", 502)

	a.viaCEPDown.Store(false)
	call[cep.Location](a, "GET", "/postal-codes/20040002", "", 200)
	call[problem](a, "GET", "/postal-codes/99999999", "", 404)
}

func TestEventsReportAJobUntilItEnds(t *testing.T) {
	a := newApp(t)
	events := bufio.NewReader(a.send("GET", "/jobs/events", "").Body)
	call[job.Job](a, "POST", "/imports", "0;52998224725;João;Silva;01001000", 202)
	for {
		line, err := events.ReadBytes('\n')
		if err != nil {
			t.Fatal(err)
		}
		data, ok := bytes.CutPrefix(line, []byte("data: "))
		if !ok {
			continue
		}
		var jobs []job.Job
		if err := json.Unmarshal(data, &jobs); err != nil {
			t.Fatal(err)
		}
		if len(jobs) == 1 && jobs[0].Status == job.Completed {
			if jobs[0].Succeeded != 1 {
				t.Errorf("job = %+v", jobs[0])
			}
			return
		}
	}
}

func TestBackup(t *testing.T) {
	a := newApp(t)
	database := call[struct{ Path string }](a, "GET", "/database", "", 200)
	body := func(path string) string { return fmt.Sprintf(`{"path":%q}`, path) }
	call[problem](a, "POST", "/database/backup", body(database.Path), 400)
	call[problem](a, "POST", "/database/backup", body("relative.db"), 400)
	call[any](a, "POST", "/database/backup", body(filepath.Join(t.TempDir(), "copy.db")), 204)
}
