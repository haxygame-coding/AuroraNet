package version

import (
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"sync"
	"time"

	goversion "github.com/hashicorp/go-version"
	log "github.com/sirupsen/logrus"
)

const (
	fetchPeriod = 30 * time.Minute

	// maxVersionResponseSize bounds the release payload the feed may return.
	maxVersionResponseSize = 256 << 10
)

var (
	// versionURL is the release feed polled for the latest published version.
	// It lists the releases instead of asking for /releases/latest, which GitHub
	// only answers when a non-prerelease release exists: the AuroraNet releases
	// are published as prereleases, and the data snapshots use non-version tags.
	versionURL = "https://api.github.com/repos/haxygame-coding/AuroraNet/releases?per_page=20"
)

// latestRelease is the part of the GitHub release payload the check reads.
type latestRelease struct {
	TagName string `json:"tag_name"`
}

// Update fetch the version info periodically and notify the onUpdateListener in case the UI version or the
// daemon version are deprecated
type Update struct {
	httpAgent       string
	uiVersion       *goversion.Version
	daemonVersion   *goversion.Version
	latestAvailable *goversion.Version
	versionsLock    sync.Mutex

	fetchTicker *time.Ticker
	fetchDone   chan struct{}

	onUpdateListener func()
	listenerLock     sync.Mutex
}

// NewUpdate instantiate Update and start to fetch the new version information
func NewUpdate(httpAgent string) *Update {
	currentVersion, err := goversion.NewVersion(version)
	if err != nil {
		currentVersion, _ = goversion.NewVersion("0.0.0")
	}

	u := &Update{
		httpAgent: httpAgent,
		uiVersion: currentVersion,
		fetchDone: make(chan struct{}),
	}

	return u
}

func NewUpdateAndStart(httpAgent string) *Update {
	u := NewUpdate(httpAgent)
	go u.StartFetcher()

	return u
}

// StopWatch stop the version info fetch loop
func (u *Update) StopWatch() {
	if u.fetchTicker == nil {
		return
	}

	u.fetchTicker.Stop()

	select {
	case u.fetchDone <- struct{}{}:
	default:
	}
}

// SetDaemonVersion update the currently running daemon version. If new version is available it will trigger
// the onUpdateListener
func (u *Update) SetDaemonVersion(newVersion string) bool {
	daemonVersion, err := goversion.NewVersion(newVersion)
	if err != nil {
		daemonVersion, _ = goversion.NewVersion("0.0.0")
	}

	u.versionsLock.Lock()
	if u.daemonVersion != nil && u.daemonVersion.Equal(daemonVersion) {
		u.versionsLock.Unlock()
		return false
	}

	u.daemonVersion = daemonVersion
	u.versionsLock.Unlock()
	return u.checkUpdate()
}

// SetOnUpdateListener set new update listener
func (u *Update) SetOnUpdateListener(updateFn func()) {
	u.listenerLock.Lock()
	defer u.listenerLock.Unlock()

	u.onUpdateListener = updateFn
	if u.isUpdateAvailable() {
		u.onUpdateListener()
	}
}

func (u *Update) LatestVersion() *goversion.Version {
	u.versionsLock.Lock()
	defer u.versionsLock.Unlock()
	return u.latestAvailable
}

func (u *Update) StartFetcher() {
	if u.fetchTicker != nil {
		return
	}
	u.fetchTicker = time.NewTicker(fetchPeriod)

	if changed := u.fetchVersion(); changed {
		u.checkUpdate()
	}

	for {
		select {
		case <-u.fetchDone:
			return
		case <-u.fetchTicker.C:
			if changed := u.fetchVersion(); changed {
				u.checkUpdate()
			}
		}
	}
}

func (u *Update) fetchVersion() bool {
	log.Debugf("fetching version info from %s", versionURL)

	req, err := http.NewRequest("GET", versionURL, nil)
	if err != nil {
		log.Errorf("failed to create request for version info: %s", err)
		return false
	}

	req.Header.Set("User-Agent", u.httpAgent)

	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		log.Errorf("failed to fetch version info: %s", err)
		return false
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		log.Errorf("invalid status code: %d", resp.StatusCode)
		return false
	}

	content, err := io.ReadAll(io.LimitReader(resp.Body, maxVersionResponseSize))
	if err != nil {
		log.Errorf("failed to read content: %s", err)
		return false
	}

	var releases []latestRelease
	if err := json.Unmarshal(content, &releases); err != nil {
		log.Errorf("failed to parse the release payload: %s", err)
		return false
	}

	latestAvailable := latestPublishedVersion(releases)
	if latestAvailable == nil {
		log.Errorf("release feed carries no version tag")
		return false
	}

	u.versionsLock.Lock()
	defer u.versionsLock.Unlock()

	if u.latestAvailable.Equal(latestAvailable) {
		return false
	}
	u.latestAvailable = latestAvailable

	return true
}

// latestPublishedVersion returns the highest version carried by the feed. Tags
// that are not application versions, such as the geolite-YYYY-MM data snapshot
// releases, are skipped. It returns nil when the feed carries no version.
func latestPublishedVersion(releases []latestRelease) *goversion.Version {
	var latest *goversion.Version

	for _, release := range releases {
		version, err := goversion.NewVersion(strings.TrimPrefix(strings.TrimSpace(release.TagName), "v"))
		if err != nil {
			continue
		}

		if latest == nil || version.GreaterThan(latest) {
			latest = version
		}
	}

	return latest
}

func (u *Update) checkUpdate() bool {
	if !u.isUpdateAvailable() {
		return false
	}

	u.listenerLock.Lock()
	defer u.listenerLock.Unlock()
	if u.onUpdateListener == nil {
		return true
	}

	go u.onUpdateListener()
	return true
}

func (u *Update) isUpdateAvailable() bool {
	u.versionsLock.Lock()
	defer u.versionsLock.Unlock()

	if u.latestAvailable == nil {
		return false
	}

	if u.latestAvailable.GreaterThan(u.uiVersion) {
		return true
	}

	if u.daemonVersion == nil {
		return false
	}

	if u.latestAvailable.GreaterThan(u.daemonVersion) {
		return true
	}
	return false
}
