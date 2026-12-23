// Package cep resolves Brazilian postal codes (CEP) into addresses, through the
// ViaCEP service and a local cache.
package cep

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"
)

// DefaultBaseURL is the public ViaCEP service.
const DefaultBaseURL = "https://viacep.com.br"

const maxResponseSize = 64 << 10

// Status is the outcome of looking a CEP up.
type Status string

const (
	Pending  Status = "pending"   // never looked up
	Resolved Status = "resolved"  // found
	NotFound Status = "not_found" // the CEP does not exist: retrying is useless
	Failed   Status = "failed"    // the service could not answer: worth retrying
)

var (
	ErrNotFound    = errors.New("postal code does not exist")
	ErrUnavailable = errors.New("postal code service unavailable")
)

// Location is what a CEP says about an address. Street and district are empty
// for towns that have a single CEP.
type Location struct {
	State    string `json:"state"`
	City     string `json:"city"`
	District string `json:"district"`
	Street   string `json:"street"`
}

var punctuation = strings.NewReplacer("-", "", ".", "", " ", "")

// Normalize removes the usual punctuation and reports whether the result is an
// eight-digit CEP.
func Normalize(value string) (string, bool) {
	code := punctuation.Replace(strings.TrimSpace(value))
	if len(code) != 8 {
		return "", false
	}
	for i := range len(code) {
		if code[i] < '0' || code[i] > '9' {
			return "", false
		}
	}
	return code, true
}

// Finder looks up one normalized CEP. It returns ErrNotFound or an error
// wrapping ErrUnavailable.
type Finder interface {
	Find(ctx context.Context, code string) (Location, error)
}

// ViaCEP is the Finder backed by the public service.
type ViaCEP struct {
	baseURL string
	client  *http.Client
	delays  []time.Duration
}

// NewViaCEP returns a client that retries temporary failures.
func NewViaCEP(baseURL string) *ViaCEP {
	return &ViaCEP{
		baseURL: strings.TrimRight(baseURL, "/"),
		client:  &http.Client{Timeout: 10 * time.Second},
		delays:  []time.Duration{500 * time.Millisecond, 1500 * time.Millisecond},
	}
}

// Find implements Finder.
func (v *ViaCEP) Find(ctx context.Context, code string) (Location, error) {
	for attempt := 0; ; attempt++ {
		location, err := v.request(ctx, code)
		if !errors.Is(err, ErrUnavailable) || attempt == len(v.delays) {
			return location, err
		}
		select {
		case <-ctx.Done():
			return Location{}, ctx.Err()
		case <-time.After(v.delays[attempt]):
		}
	}
}

func (v *ViaCEP) request(ctx context.Context, code string) (Location, error) {
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, v.baseURL+"/ws/"+code+"/json/", nil)
	if err != nil {
		return Location{}, err
	}
	response, err := v.client.Do(request)
	if err != nil {
		if ctx.Err() != nil {
			return Location{}, ctx.Err()
		}
		return Location{}, fmt.Errorf("%w: %w", ErrUnavailable, err)
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusOK {
		return Location{}, fmt.Errorf("%w: HTTP %d", ErrUnavailable, response.StatusCode)
	}

	var body struct {
		Missing  any    `json:"erro"` // true or "true", depending on the API version
		State    string `json:"uf"`
		City     string `json:"localidade"`
		District string `json:"bairro"`
		Street   string `json:"logradouro"`
	}
	if err := json.NewDecoder(io.LimitReader(response.Body, maxResponseSize)).Decode(&body); err != nil {
		return Location{}, fmt.Errorf("%w: invalid response: %w", ErrUnavailable, err)
	}
	if body.Missing == true || body.Missing == "true" {
		return Location{}, ErrNotFound
	}
	if body.State == "" || body.City == "" {
		return Location{}, fmt.Errorf("%w: incomplete response", ErrUnavailable)
	}
	return Location{State: body.State, City: body.City, District: body.District, Street: body.Street}, nil
}
