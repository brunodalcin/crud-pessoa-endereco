// Command engine is the backend of Cadastro Local. The desktop application
// starts it, reads the chosen port from its standard output and stops it by
// closing its standard input.
package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"log/slog"
	"net"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/cep"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/httpapi"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/importer"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/job"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/person"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/storage"
)

func main() {
	database := flag.String("database", "", "path of the SQLite database file")
	address := flag.String("address", "127.0.0.1:0", "address to listen on; port 0 picks a free one")
	viaCEP := flag.String("viacep", cep.DefaultBaseURL, "base URL of the ViaCEP service")
	flag.Parse()

	// The token comes from the environment because the command line of a process
	// is visible to the other programs on the machine.
	if err := run(*database, *address, *viaCEP, os.Getenv("ENGINE_TOKEN")); err != nil {
		slog.Error("engine stopped", "error", err)
		os.Exit(1)
	}
}

func run(database, address, viaCEP, token string) error {
	if database == "" || token == "" {
		return errors.New("the -database flag and the ENGINE_TOKEN variable are required")
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	go func() {
		// Standard input closes when the parent process ends, however it ends,
		// so a crash of the interface never leaves an orphan engine behind.
		io.Copy(io.Discard, os.Stdin)
		stop()
	}()

	db, err := storage.Open(ctx, database)
	if err != nil {
		return err
	}
	defer db.Close()
	if err := importer.RemoveCopies(database); err != nil {
		slog.Warn("could not remove leftovers of an import", "error", err)
	}
	jobs, err := job.NewManager(ctx, db)
	if err != nil {
		return err
	}
	defer jobs.Close()

	api := &httpapi.Server{
		DB:          db,
		People:      person.NewStore(db),
		PostalCodes: cep.NewService(db, cep.NewViaCEP(viaCEP)),
		Jobs:        jobs,
		Token:       token,
	}
	// Requests derive from ctx, which ends the event streams on shutdown.
	server := &http.Server{
		Handler:           api.Handler(),
		ReadHeaderTimeout: 10 * time.Second,
		BaseContext:       func(net.Listener) context.Context { return ctx },
	}

	listener, err := net.Listen("tcp", address)
	if err != nil {
		return fmt.Errorf("listen: %w", err)
	}
	if err := json.NewEncoder(os.Stdout).Encode(map[string]int{"port": listener.Addr().(*net.TCPAddr).Port}); err != nil {
		return fmt.Errorf("announce port: %w", err)
	}

	failed := make(chan error, 1)
	go func() { failed <- server.Serve(listener) }()
	select {
	case err := <-failed:
		return err
	case <-ctx.Done():
	}
	deadline, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	return server.Shutdown(deadline)
}
