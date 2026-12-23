package httpapi

import (
	"encoding/csv"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/importer"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/job"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/sample"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/stats"
)

const (
	recentJobs       = 50
	defaultErrorPage = 50
	heartbeat        = 20 * time.Second
)

func (s *Server) importFile(w http.ResponseWriter, r *http.Request) error {
	name := strings.TrimSpace(r.URL.Query().Get("fileName"))
	if name == "" {
		name = "importação.csv"
	}
	return s.startImport(w, r, name, http.MaxBytesReader(w, r.Body, maxImportSize))
}

func (s *Server) importSample(w http.ResponseWriter, r *http.Request) error {
	summary, err := stats.Load(r.Context(), s.DB)
	if err != nil {
		return err
	}
	if summary.Total > 0 {
		return problem{Status: http.StatusConflict, Title: "Os dados de exemplo só podem ser carregados em um cadastro vazio."}
	}
	file, err := sample.Open()
	if err != nil {
		return err
	}
	defer file.Close()
	return s.startImport(w, r, sample.FileName, file)
}

// startImport copies the content to disk first, because the import outlives
// the request that carries it.
func (s *Server) startImport(w http.ResponseWriter, r *http.Request, name string, content io.Reader) (err error) {
	file, err := os.CreateTemp("", "cadastro-local-*.csv")
	if err != nil {
		return fmt.Errorf("create import file: %w", err)
	}
	defer func() {
		if err != nil {
			os.Remove(file.Name())
		}
	}()
	_, err = io.Copy(file, content)
	if closeErr := file.Close(); err == nil {
		err = closeErr
	}
	if err != nil {
		return fmt.Errorf("receive import file: %w", err)
	}

	created, err := s.Jobs.Start(r.Context(), job.Import, name, importer.File(file.Name()))
	if err != nil {
		return err
	}
	return writeJSON(w, http.StatusAccepted, created)
}

func (s *Server) resolvePostalCodes(w http.ResponseWriter, r *http.Request) error {
	created, err := s.Jobs.Start(r.Context(), job.PostalCodes, "Consulta de CEPs", s.PostalCodes.ResolvePending)
	if err != nil {
		return err
	}
	return writeJSON(w, http.StatusAccepted, created)
}

func (s *Server) listJobs(w http.ResponseWriter, r *http.Request) error {
	jobs, err := s.Jobs.List(r.Context(), job.Kind(r.URL.Query().Get("kind")), recentJobs)
	if err != nil {
		return err
	}
	return writeJSON(w, http.StatusOK, jobs)
}

func (s *Server) getJob(w http.ResponseWriter, r *http.Request) error {
	id, err := pathID(r)
	if err != nil {
		return err
	}
	found, err := s.Jobs.Get(r.Context(), id)
	if err != nil {
		return err
	}
	return writeJSON(w, http.StatusOK, found)
}

func (s *Server) cancelJob(w http.ResponseWriter, r *http.Request) error {
	id, err := pathID(r)
	if err != nil {
		return err
	}
	if err := s.Jobs.Cancel(r.Context(), id); err != nil {
		return err
	}
	w.WriteHeader(http.StatusAccepted)
	return nil
}

func (s *Server) listJobErrors(w http.ResponseWriter, r *http.Request) error {
	id, err := pathID(r)
	if err != nil {
		return err
	}
	page, err := queryInt(r, "page", 1)
	if err != nil {
		return err
	}
	found, err := s.Jobs.Get(r.Context(), id)
	if err != nil {
		return err
	}
	items := []job.Error{}
	err = s.Jobs.Errors(r.Context(), id, defaultErrorPage, (page-1)*defaultErrorPage, func(item job.Error) error {
		items = append(items, item)
		return nil
	})
	if err != nil {
		return err
	}
	return writeJSON(w, http.StatusOK, map[string]any{
		"items": items, "page": page, "pageSize": defaultErrorPage, "total": found.Rejected,
	})
}

func (s *Server) exportJobErrors(w http.ResponseWriter, r *http.Request) error {
	id, err := pathID(r)
	if err != nil {
		return err
	}
	if _, err := s.Jobs.Get(r.Context(), id); err != nil {
		return err
	}
	w.Header().Set("Content-Type", "text/csv; charset=utf-8")
	w.Header().Set("Content-Disposition", fmt.Sprintf(`attachment; filename="erros-%d.csv"`, id))
	io.WriteString(w, "\uFEFF") // without it, Excel misreads the accents

	report := csv.NewWriter(w)
	report.Comma = ';'
	report.Write([]string{"linha", "valor", "motivo"})
	err = s.Jobs.Errors(r.Context(), id, -1, 0, func(item job.Error) error {
		line := ""
		if item.Line > 0 {
			line = strconv.Itoa(item.Line)
		}
		return report.Write([]string{line, neutralizeFormula(item.Value), item.Reason})
	})
	report.Flush()
	if err != nil {
		// The status line is gone, so aborting is the only way to signal it.
		panic(http.ErrAbortHandler)
	}
	return nil
}

// neutralizeFormula stops a spreadsheet from running a rejected value such as
// "=cmd()" as a formula when the report is opened.
func neutralizeFormula(value string) string {
	if value != "" && strings.ContainsRune("=+-@\t\r", rune(value[0])) {
		return "'" + value
	}
	return value
}

// streamJobs sends job changes as Server-Sent Events. It starts with the
// recent jobs, so that a client that reconnects never misses an outcome.
func (s *Server) streamJobs(w http.ResponseWriter, r *http.Request) error {
	changes := s.Jobs.Subscribe()
	defer changes.Close()
	recent, err := s.Jobs.List(r.Context(), "", recentJobs)
	if err != nil {
		return err
	}

	w.Header().Set("Content-Type", "text/event-stream")
	w.Header().Set("Cache-Control", "no-store")
	stream := http.NewResponseController(w)
	send := func(jobs []job.Job) error {
		body, err := json.Marshal(jobs)
		if err != nil {
			return err
		}
		if _, err := fmt.Fprintf(w, "event: jobs\ndata: %s\n\n", body); err != nil {
			return err
		}
		return stream.Flush()
	}
	if send(recent) != nil {
		return nil
	}

	alive := time.NewTicker(heartbeat)
	defer alive.Stop()
	for {
		select {
		case <-r.Context().Done():
			return nil
		case <-changes.Changed:
			if send(changes.Take()) != nil {
				return nil
			}
		case <-alive.C:
			if _, err := io.WriteString(w, ": alive\n\n"); err != nil || stream.Flush() != nil {
				return nil
			}
		}
	}
}
