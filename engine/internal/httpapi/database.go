package httpapi

import (
	"fmt"
	"net/http"
	"path/filepath"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/stats"
)

func (s *Server) stats(w http.ResponseWriter, r *http.Request) error {
	summary, err := stats.Load(r.Context(), s.DB)
	if err != nil {
		return err
	}
	return writeJSON(w, http.StatusOK, summary)
}

func (s *Server) database(w http.ResponseWriter, r *http.Request) error {
	var size int64
	err := s.DB.Read.QueryRowContext(r.Context(),
		"SELECT page_count * page_size FROM pragma_page_count, pragma_page_size").Scan(&size)
	if err != nil {
		return fmt.Errorf("read database size: %w", err)
	}
	return writeJSON(w, http.StatusOK, map[string]any{"path": s.DB.Path, "size": size})
}

func (s *Server) backup(w http.ResponseWriter, r *http.Request) error {
	var body struct {
		Path string `json:"path"`
	}
	if err := readJSON(w, r, &body); err != nil {
		return err
	}
	if !filepath.IsAbs(body.Path) || filepath.Clean(body.Path) == filepath.Clean(s.DB.Path) {
		return problem{Status: http.StatusBadRequest, Title: "Escolha outro local para o backup."}
	}
	if err := s.DB.Backup(r.Context(), body.Path); err != nil {
		return err
	}
	w.WriteHeader(http.StatusNoContent)
	return nil
}
