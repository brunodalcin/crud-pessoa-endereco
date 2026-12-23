// Package stats summarizes the database for the dashboard.
package stats

import (
	"context"
	"fmt"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/cep"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/storage"
)

// Summary counts people. Every number refers to people, not to postal codes.
type Summary struct {
	Total       int                `json:"total"`
	Individuals int                `json:"individuals"`
	Companies   int                `json:"companies"`
	ByStatus    map[cep.Status]int `json:"byStatus"`
	ByState     []StateCount       `json:"byState"`
}

// StateCount is the number of people in one state (UF).
type StateCount struct {
	State string `json:"state"`
	Count int    `json:"count"`
}

// Load computes the summary, with the most populated states first.
func Load(ctx context.Context, db *storage.DB) (Summary, error) {
	summary := Summary{
		ByStatus: map[cep.Status]int{cep.Pending: 0, cep.Resolved: 0, cep.NotFound: 0, cep.Failed: 0},
		ByState:  []StateCount{},
	}

	err := db.Read.QueryRowContext(ctx,
		"SELECT count(*), count(*) FILTER (WHERE type = 'individual'), count(*) FILTER (WHERE type = 'company') FROM persons").
		Scan(&summary.Total, &summary.Individuals, &summary.Companies)
	if err != nil {
		return Summary{}, fmt.Errorf("count people: %w", err)
	}

	rows, err := db.Read.QueryContext(ctx, `
		SELECT c.status, c.state, count(*) AS people
		FROM addresses a JOIN postal_codes c ON c.code = a.postal_code
		GROUP BY c.status, c.state
		ORDER BY people DESC, c.state`)
	if err != nil {
		return Summary{}, fmt.Errorf("group people: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var status cep.Status
		var state string
		var count int
		if err := rows.Scan(&status, &state, &count); err != nil {
			return Summary{}, err
		}
		summary.ByStatus[status] += count
		if status == cep.Resolved {
			summary.ByState = append(summary.ByState, StateCount{State: state, Count: count})
		}
	}
	return summary, rows.Err()
}
