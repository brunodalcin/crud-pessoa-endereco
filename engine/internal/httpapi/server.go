// Package httpapi exposes the engine over HTTP to the desktop application.
package httpapi

import (
	"crypto/subtle"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/cep"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/job"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/person"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/storage"
)

const (
	maxBodySize   = 1 << 20
	maxImportSize = 200 << 20
)

// Server holds what the handlers need.
type Server struct {
	DB          *storage.DB
	People      *person.Store
	PostalCodes *cep.Service
	Jobs        *job.Manager
	Token       string
}

// Handler returns the routes, all of them behind the session token.
func (s *Server) Handler() http.Handler {
	mux := http.NewServeMux()

	mux.HandleFunc("GET /api/v1/persons", handle(s.listPersons))
	mux.HandleFunc("POST /api/v1/persons", handle(s.createPerson))
	mux.HandleFunc("GET /api/v1/persons/{id}", handle(s.getPerson))
	mux.HandleFunc("PUT /api/v1/persons/{id}", handle(s.updatePerson))
	mux.HandleFunc("DELETE /api/v1/persons/{id}", handle(s.deletePerson))

	mux.HandleFunc("GET /api/v1/postal-codes/{code}", handle(s.lookupPostalCode))
	mux.HandleFunc("POST /api/v1/postal-codes/resolve", handle(s.resolvePostalCodes))

	mux.HandleFunc("POST /api/v1/imports", handle(s.importFile))
	mux.HandleFunc("POST /api/v1/imports/sample", handle(s.importSample))

	mux.HandleFunc("GET /api/v1/jobs", handle(s.listJobs))
	mux.HandleFunc("GET /api/v1/jobs/events", handle(s.streamJobs))
	mux.HandleFunc("GET /api/v1/jobs/{id}", handle(s.getJob))
	mux.HandleFunc("POST /api/v1/jobs/{id}/cancel", handle(s.cancelJob))
	mux.HandleFunc("GET /api/v1/jobs/{id}/errors", handle(s.listJobErrors))
	mux.HandleFunc("GET /api/v1/jobs/{id}/errors.csv", handle(s.exportJobErrors))

	mux.HandleFunc("GET /api/v1/stats", handle(s.stats))
	mux.HandleFunc("GET /api/v1/database", handle(s.database))
	mux.HandleFunc("POST /api/v1/database/backup", handle(s.backup))

	mux.HandleFunc("/", handle(func(http.ResponseWriter, *http.Request) error {
		return problem{Status: http.StatusNotFound, Title: "Rota não encontrada."}
	}))
	return logRequests(s.authenticate(mux))
}

// authenticate keeps out every other program on the machine, and any web page
// that guesses the port: only the desktop application knows the token.
func (s *Server) authenticate(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		token, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
		if !ok || s.Token == "" || subtle.ConstantTimeCompare([]byte(token), []byte(s.Token)) != 1 {
			writeProblem(w, problem{Status: http.StatusUnauthorized, Title: "Acesso não autorizado."})
			return
		}
		next.ServeHTTP(w, r)
	})
}

func logRequests(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		recorder := &statusRecorder{ResponseWriter: w, status: http.StatusOK}
		next.ServeHTTP(recorder, r)
		// The path carries no personal data; the query string may, so it stays out.
		slog.Info("request", "method", r.Method, "path", r.URL.Path, "status", recorder.status,
			"duration", time.Since(start).Round(time.Microsecond))
	})
}

type statusRecorder struct {
	http.ResponseWriter
	status int
}

func (r *statusRecorder) WriteHeader(status int) {
	r.status = status
	r.ResponseWriter.WriteHeader(status)
}

// Unwrap lets http.ResponseController reach Flush on the original writer.
func (r *statusRecorder) Unwrap() http.ResponseWriter { return r.ResponseWriter }
