package cep

import (
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

func newTestClient(t *testing.T, handler http.HandlerFunc) *ViaCEP {
	server := httptest.NewServer(handler)
	t.Cleanup(server.Close)
	client := NewViaCEP(server.URL)
	client.delays = []time.Duration{time.Millisecond, time.Millisecond}
	return client
}

func TestFind(t *testing.T) {
	client := newTestClient(t, func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/ws/01001000/json/" {
			t.Errorf("path = %s", r.URL.Path)
		}
		w.Write([]byte(`{"cep":"01001-000","logradouro":"Praça da Sé","bairro":"Sé","localidade":"São Paulo","uf":"SP"}`))
	})
	got, err := client.Find(t.Context(), "01001000")
	if want := (Location{State: "SP", City: "São Paulo", District: "Sé", Street: "Praça da Sé"}); err != nil || got != want {
		t.Errorf("Find = %+v, %v", got, err)
	}
}

func TestFindRecognizesBothFormsOfNotFound(t *testing.T) {
	for _, body := range []string{`{"erro": true}`, `{"erro": "true"}`} {
		client := newTestClient(t, func(w http.ResponseWriter, _ *http.Request) { w.Write([]byte(body)) })
		if _, err := client.Find(t.Context(), "99999999"); !errors.Is(err, ErrNotFound) {
			t.Errorf("%s: err = %v", body, err)
		}
	}
}

func TestFindRetriesTemporaryFailures(t *testing.T) {
	calls := 0
	client := newTestClient(t, func(w http.ResponseWriter, _ *http.Request) {
		if calls++; calls < 3 {
			w.WriteHeader(http.StatusTooManyRequests)
			return
		}
		w.Write([]byte(`{"localidade":"São Paulo","uf":"SP"}`))
	})
	if _, err := client.Find(t.Context(), "01001000"); err != nil || calls != 3 {
		t.Errorf("err = %v after %d calls", err, calls)
	}
}

func TestFindGivesUp(t *testing.T) {
	for name, handler := range map[string]http.HandlerFunc{
		"server error":  func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusInternalServerError) },
		"not JSON":      func(w http.ResponseWriter, _ *http.Request) { w.Write([]byte("<html>")) },
		"empty address": func(w http.ResponseWriter, _ *http.Request) { w.Write([]byte("{}")) },
	} {
		client := newTestClient(t, handler)
		if _, err := client.Find(t.Context(), "01001000"); !errors.Is(err, ErrUnavailable) {
			t.Errorf("%s: err = %v", name, err)
		}
	}
}
