package version

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"sync"
	"testing"
	"time"
)

const httpAgent = "pkg/test"

func TestNewUpdate(t *testing.T) {
	version = "1.0.0"
	svr := newReleaseServer("v10.0.0")
	defer svr.Close()
	versionURL = svr.URL

	wg := &sync.WaitGroup{}
	wg.Add(1)

	onUpdate := false
	u := NewUpdateAndStart(httpAgent)
	defer u.StopWatch()
	u.SetOnUpdateListener(func() {
		onUpdate = true
		wg.Done()
	})

	waitTimeout(wg)
	if onUpdate != true {
		t.Errorf("update not found")
	}
}

func TestDoNotUpdate(t *testing.T) {
	version = "11.0.0"
	svr := newReleaseServer("v10.0.0")
	defer svr.Close()
	versionURL = svr.URL

	wg := &sync.WaitGroup{}
	wg.Add(1)

	onUpdate := false
	u := NewUpdateAndStart(httpAgent)
	defer u.StopWatch()
	u.SetOnUpdateListener(func() {
		onUpdate = true
		wg.Done()
	})

	waitTimeout(wg)
	if onUpdate == true {
		t.Errorf("invalid update")
	}
}

func TestDaemonUpdate(t *testing.T) {
	version = "11.0.0"
	svr := newReleaseServer("v11.0.0")
	defer svr.Close()
	versionURL = svr.URL

	wg := &sync.WaitGroup{}
	wg.Add(1)

	onUpdate := false
	u := NewUpdateAndStart(httpAgent)
	defer u.StopWatch()
	u.SetOnUpdateListener(func() {
		onUpdate = true
		wg.Done()
	})

	u.SetDaemonVersion("10.0.0")

	waitTimeout(wg)
	if onUpdate != true {
		t.Errorf("invalid daemon version check")
	}
}

// newReleaseServer serves a GitHub release feed carrying the given tags, newest
// first, the way the releases endpoint answers.
func newReleaseServer(tags ...string) *httptest.Server {
	return httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")

		releases := make([]latestRelease, 0, len(tags))
		for _, tag := range tags {
			releases = append(releases, latestRelease{TagName: tag})
		}

		if err := json.NewEncoder(w).Encode(releases); err != nil {
			return
		}
	}))
}

func TestLatestPublishedVersion(t *testing.T) {
	tests := []struct {
		name     string
		tags     []string
		expected string
	}{
		{
			name:     "newest version wins",
			tags:     []string{"v0.72.6", "v0.71.6", "v0.71.5"},
			expected: "0.72.6",
		},
		{
			name:     "data snapshots are skipped",
			tags:     []string{"geolite-2026-12", "v0.71.6"},
			expected: "0.71.6",
		},
		{
			name:     "no version tag",
			tags:     []string{"geolite-2026-12"},
			expected: "",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			releases := make([]latestRelease, 0, len(tc.tags))
			for _, tag := range tc.tags {
				releases = append(releases, latestRelease{TagName: tag})
			}

			got := latestPublishedVersion(releases)
			if tc.expected == "" {
				if got != nil {
					t.Fatalf("latestPublishedVersion = %v, want nil", got)
				}
				return
			}

			if got == nil || got.String() != tc.expected {
				t.Fatalf("latestPublishedVersion = %v, want %s", got, tc.expected)
			}
		})
	}
}

func waitTimeout(wg *sync.WaitGroup) {
	c := make(chan struct{})
	go func() {
		wg.Wait()
		close(c)
	}()
	select {
	case <-c:
		return
	case <-time.After(time.Second):
		return
	}
}
