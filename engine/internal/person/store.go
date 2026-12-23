package person

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"strings"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/cep"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/document"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/storage"
)

const (
	defaultPageSize = 25
	maxPageSize     = 200
)

const selectPerson = `
SELECT p.id, p.type, p.document, p.first_name, p.last_name, p.registered_on,
       a.postal_code, a.number, a.complement,
       coalesce(nullif(c.street, ''), a.street),
       coalesce(nullif(c.district, ''), a.district),
       c.city, c.state, c.status`

const fromPerson = `
FROM persons p
JOIN addresses a ON a.person_id = p.id
JOIN postal_codes c ON c.code = a.postal_code`

// sortColumns is a closed list: column names cannot be bound as parameters.
var sortColumns = map[string]string{
	"name":         "p.search_name",
	"registeredOn": "p.registered_on",
}

// Filter narrows and orders a listing. Zero values mean "any".
type Filter struct {
	Search     string
	Type       Type
	Status     cep.Status
	State      string
	Sort       string
	Descending bool
	Page       int
	PageSize   int
}

// Page is one slice of a listing plus what is needed to navigate it.
type Page struct {
	Items    []Person `json:"items"`
	Page     int      `json:"page"`
	PageSize int      `json:"pageSize"`
	Total    int      `json:"total"`
}

// Store persists people in SQLite.
type Store struct {
	db *storage.DB
}

// NewStore returns a Store over an open database.
func NewStore(db *storage.DB) *Store {
	return &Store{db: db}
}

// Get returns one person or ErrNotFound.
func (s *Store) Get(ctx context.Context, id int64) (Person, error) {
	found, err := scanPerson(s.db.Read.QueryRowContext(ctx, selectPerson+fromPerson+" WHERE p.id = ?", id))
	if errors.Is(err, sql.ErrNoRows) {
		return Person{}, ErrNotFound
	}
	return found, err
}

// List returns one page of the people matching the filter.
func (s *Store) List(ctx context.Context, filter Filter) (Page, error) {
	page := Page{Items: []Person{}, Page: max(filter.Page, 1), PageSize: filter.PageSize}
	if page.PageSize <= 0 {
		page.PageSize = defaultPageSize
	}
	page.PageSize = min(page.PageSize, maxPageSize)

	where, args := filter.where()
	if err := s.db.Read.QueryRowContext(ctx, "SELECT count(*)"+fromPerson+where, args...).Scan(&page.Total); err != nil {
		return Page{}, fmt.Errorf("count people: %w", err)
	}

	args = append(args, page.PageSize, (page.Page-1)*page.PageSize)
	rows, err := s.db.Read.QueryContext(ctx, selectPerson+fromPerson+where+filter.orderBy()+" LIMIT ? OFFSET ?", args...)
	if err != nil {
		return Page{}, fmt.Errorf("list people: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		item, err := scanPerson(rows)
		if err != nil {
			return Page{}, err
		}
		page.Items = append(page.Items, item)
	}
	return page, rows.Err()
}

// Create stores a normalized input and returns the saved person.
func (s *Store) Create(ctx context.Context, in Input) (Person, error) {
	var id int64
	err := s.db.Tx(ctx, func(tx *sql.Tx) error {
		inserter, err := NewInserter(ctx, tx)
		if err != nil {
			return err
		}
		id, err = inserter.Insert(ctx, in)
		return err
	})
	if err != nil {
		return Person{}, err
	}
	return s.Get(ctx, id)
}

// Inserter adds many people inside one transaction, compiling each statement
// only once. It is done when the transaction ends.
type Inserter struct {
	person  *sql.Stmt
	address addressWriter
}

// NewInserter prepares the statements in the caller's transaction.
func NewInserter(ctx context.Context, tx *sql.Tx) (*Inserter, error) {
	person, err := tx.PrepareContext(ctx, `
		INSERT INTO persons (type, document, first_name, last_name, registered_on, search_name)
		VALUES (?, ?, ?, ?, ?, ?)
		ON CONFLICT (document) DO NOTHING`)
	if err != nil {
		return nil, fmt.Errorf("prepare person: %w", err)
	}
	address, err := newAddressWriter(ctx, tx)
	if err != nil {
		return nil, err
	}
	return &Inserter{person: person, address: address}, nil
}

// Insert adds one normalized person. A duplicate document returns
// ErrDuplicateDocument and leaves the transaction usable, which lets an import
// skip the line and carry on.
func (i *Inserter) Insert(ctx context.Context, in Input) (int64, error) {
	result, err := i.person.ExecContext(ctx,
		in.Type, in.Document, in.FirstName, in.LastName, in.RegisteredOn, searchKey(in.FirstName+" "+in.LastName))
	if err != nil {
		return 0, fmt.Errorf("insert person: %w", err)
	}
	if affected, err := result.RowsAffected(); err != nil {
		return 0, err
	} else if affected == 0 {
		return 0, ErrDuplicateDocument
	}
	id, err := result.LastInsertId()
	if err != nil {
		return 0, err
	}
	return id, i.address.save(ctx, id, in.Address)
}

// Update replaces every editable field of a person.
func (s *Store) Update(ctx context.Context, id int64, in Input) (Person, error) {
	err := s.db.Tx(ctx, func(tx *sql.Tx) error {
		var taken bool
		err := tx.QueryRowContext(ctx, "SELECT EXISTS (SELECT 1 FROM persons WHERE document = ? AND id <> ?)",
			in.Document, id).Scan(&taken)
		if err != nil {
			return fmt.Errorf("check document: %w", err)
		}
		if taken {
			return ErrDuplicateDocument
		}

		result, err := tx.ExecContext(ctx, `
			UPDATE persons
			SET type = ?, document = ?, first_name = ?, last_name = ?, registered_on = ?, search_name = ?
			WHERE id = ?`,
			in.Type, in.Document, in.FirstName, in.LastName, in.RegisteredOn,
			searchKey(in.FirstName+" "+in.LastName), id)
		if err := requireRow(result, err); err != nil {
			return err
		}
		address, err := newAddressWriter(ctx, tx)
		if err != nil {
			return err
		}
		return address.save(ctx, id, in.Address)
	})
	if err != nil {
		return Person{}, err
	}
	return s.Get(ctx, id)
}

// Delete removes a person and, through the foreign key, the address.
func (s *Store) Delete(ctx context.Context, id int64) error {
	return requireRow(s.db.Write.ExecContext(ctx, "DELETE FROM persons WHERE id = ?", id))
}

type addressWriter struct {
	postalCode *sql.Stmt
	address    *sql.Stmt
}

func newAddressWriter(ctx context.Context, tx *sql.Tx) (addressWriter, error) {
	postalCode, err := tx.PrepareContext(ctx, "INSERT INTO postal_codes (code) VALUES (?) ON CONFLICT DO NOTHING")
	if err != nil {
		return addressWriter{}, fmt.Errorf("prepare postal code: %w", err)
	}
	address, err := tx.PrepareContext(ctx, `
		INSERT INTO addresses (person_id, postal_code, number, complement, street, district)
		VALUES (?, ?, ?, ?, ?, ?)
		ON CONFLICT (person_id) DO UPDATE SET
			postal_code = excluded.postal_code, number = excluded.number, complement = excluded.complement,
			street = excluded.street, district = excluded.district`)
	if err != nil {
		return addressWriter{}, fmt.Errorf("prepare address: %w", err)
	}
	return addressWriter{postalCode: postalCode, address: address}, nil
}

func (w addressWriter) save(ctx context.Context, personID int64, address AddressInput) error {
	if _, err := w.postalCode.ExecContext(ctx, address.PostalCode); err != nil {
		return fmt.Errorf("register postal code: %w", err)
	}
	_, err := w.address.ExecContext(ctx,
		personID, address.PostalCode, address.Number, address.Complement, address.Street, address.District)
	if err != nil {
		return fmt.Errorf("save address: %w", err)
	}
	return nil
}

func requireRow(result sql.Result, err error) error {
	if err != nil {
		return err
	}
	if affected, err := result.RowsAffected(); err != nil {
		return err
	} else if affected == 0 {
		return ErrNotFound
	}
	return nil
}

func scanPerson(row interface{ Scan(...any) error }) (Person, error) {
	var p Person
	err := row.Scan(&p.ID, &p.Type, &p.Document, &p.FirstName, &p.LastName, &p.RegisteredOn,
		&p.Address.PostalCode, &p.Address.Number, &p.Address.Complement, &p.Address.Street,
		&p.Address.District, &p.Address.City, &p.Address.State, &p.Address.Status)
	return p, err
}

func (f Filter) where() (string, []any) {
	var conditions []string
	var args []any
	add := func(condition string, values ...any) {
		conditions = append(conditions, condition)
		args = append(args, values...)
	}

	if search := strings.TrimSpace(f.Search); search != "" {
		// Every word must appear in the name, in any order; or the whole text
		// must be part of the document.
		var alternatives, names []string
		var values []any
		for _, word := range strings.Fields(searchKey(search)) {
			names = append(names, `p.search_name LIKE ? ESCAPE '\'`)
			values = append(values, contains(word))
		}
		if len(names) > 0 {
			alternatives = append(alternatives, "("+strings.Join(names, " AND ")+")")
		}
		if number := document.Normalize(search); number != "" {
			alternatives = append(alternatives, `p.document LIKE ? ESCAPE '\'`)
			values = append(values, contains(number))
		}
		if len(alternatives) > 0 {
			add("("+strings.Join(alternatives, " OR ")+")", values...)
		}
	}
	if f.Type != "" {
		add("p.type = ?", f.Type)
	}
	if f.Status != "" {
		add("c.status = ?", f.Status)
	}
	if f.State != "" {
		add("c.state = ?", strings.ToUpper(f.State))
	}
	if len(conditions) == 0 {
		return "", nil
	}
	return " WHERE " + strings.Join(conditions, " AND "), args
}

func (f Filter) orderBy() string {
	direction := " ASC"
	if f.Descending {
		direction = " DESC"
	}
	if column, ok := sortColumns[f.Sort]; ok {
		return " ORDER BY " + column + direction + ", p.id" + direction
	}
	return " ORDER BY p.id DESC"
}

func contains(value string) string {
	return "%" + strings.NewReplacer(`\`, `\\`, "%", `\%`, "_", `\_`).Replace(value) + "%"
}
