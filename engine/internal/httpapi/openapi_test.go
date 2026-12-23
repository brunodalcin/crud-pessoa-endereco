package httpapi_test

import (
	"os"
	"regexp"
	"slices"
	"strings"
	"testing"
)

// TestOpenAPIDescribesEveryRoute fails when a route is added, renamed or
// removed without updating the documentation.
func TestOpenAPIDescribesEveryRoute(t *testing.T) {
	source, err := os.ReadFile("server.go")
	if err != nil {
		t.Fatal(err)
	}
	var routes []string
	for _, match := range regexp.MustCompile(`"([A-Z]+ /api/[^"]+)"`).FindAllStringSubmatch(string(source), -1) {
		routes = append(routes, match[1])
	}

	specification, err := os.ReadFile("../../api/openapi.yaml")
	if err != nil {
		t.Fatal(err)
	}
	var documented []string
	path := ""
	for line := range strings.Lines(string(specification)) {
		line = strings.TrimRight(line, "\r\n")
		if match := regexp.MustCompile(`^  (/api/.*):$`).FindStringSubmatch(line); match != nil {
			path = match[1]
		} else if match := regexp.MustCompile(`^    (get|post|put|delete):$`).FindStringSubmatch(line); match != nil {
			documented = append(documented, strings.ToUpper(match[1])+" "+path)
		}
	}

	slices.Sort(routes)
	slices.Sort(documented)
	if len(routes) == 0 || !slices.Equal(routes, documented) {
		t.Errorf("routes:\n%s\n\ndocumented:\n%s", strings.Join(routes, "\n"), strings.Join(documented, "\n"))
	}
}
