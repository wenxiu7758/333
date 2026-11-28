package main

import (
	"context"
	"crypto/tls"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"time"
)

var tgTokenURLRe = regexp.MustCompile(`(/bot)([^/\s]+)`)

func redactBotToken(msg, token string) string {
	out := msg
	if token != "" {
		out = strings.ReplaceAll(out, token, maskBotToken(token))
	}
	out = tgTokenURLRe.ReplaceAllString(out, `$1***`)
	return out
}

type dnsCacheEntry struct {
	ips       []string
	expiresAt time.Time
}

var (
	dnsCacheMu sync.RWMutex
	dnsCache   = map[string]dnsCacheEntry{}
)

type resilientTransportSet struct {
	http1 *http.Transport
	h2    *http.Transport
}

func collectTermuxDNSServers() []string {
	seen := map[string]bool{}
	var servers []string
	addServer := func(ipStr string) {
		ipStr = strings.TrimSpace(ipStr)
		ip := net.ParseIP(ipStr)
		if ip == nil {
			return
		}
		if ip.IsLoopback() {
			return
		}
		ep := net.JoinHostPort(ip.String(), "53")
		if !seen[ep] {
			seen[ep] = true
			servers = append(servers, ep)
		}
	}

	var resolvPaths []string
	if prefix := strings.TrimSpace(os.Getenv("PREFIX")); prefix != "" {
		resolvPaths = append(resolvPaths, filepath.Join(prefix, "etc", "resolv.conf"))
	}
	resolvPaths = append(resolvPaths,
		"/data/data/com.termux/files/usr/etc/resolv.conf",
		"/etc/resolv.conf",
	)
	for _, p := range resolvPaths {
		raw, err := os.ReadFile(p)
		if err != nil {
			continue
		}
		for _, line := range strings.Split(string(raw), "\n") {
			fields := strings.Fields(line)
			if len(fields) >= 2 && fields[0] == "nameserver" {
				addServer(fields[1])
			}
		}
	}

	// Reliable public IPv4 UDP DNS fallbacks for Android CGO_ENABLED=0 builds
	for _, fallback := range []string{"223.5.5.5", "119.29.29.29", "1.1.1.1", "8.8.8.8"} {
		addServer(fallback)
	}
	return servers
}

var dohDirectClient = &http.Client{
	Timeout: 3 * time.Second,
	Transport: &http.Transport{
		DialContext: (&net.Dialer{
			Timeout:   2500 * time.Millisecond,
			KeepAlive: 15 * time.Second,
		}).DialContext,
		TLSHandshakeTimeout: 2500 * time.Millisecond,
		DisableKeepAlives:   true,
	},
}

func queryDoHIPv4(ctx context.Context, endpoint, host string) []string {
	u := fmt.Sprintf("%s?name=%s&type=1", endpoint, url.QueryEscape(host))
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, u, nil)
	if err != nil {
		return nil
	}
	req.Header.Set("Accept", "application/dns-json")
	resp, err := dohDirectClient.Do(req)
	if err != nil {
		return nil
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return nil
	}
	var parsed struct {
		Status int `json:"Status"`
		Answer []struct {
			Type int    `json:"type"`
			Data string `json:"data"`
		} `json:"Answer"`
	}
	if err := json.NewDecoder(io.LimitReader(resp.Body, 32<<10)).Decode(&parsed); err != nil {
		return nil
	}
	var ips []string
	for _, ans := range parsed.Answer {
		if ans.Type == 1 {
			if ip := net.ParseIP(strings.TrimSpace(ans.Data)).To4(); ip != nil {
				ips = append(ips, ip.String())
			}
		}
	}
	return ips
}

func isValidPublicIPv4(ip net.IP) bool {
	if ip == nil {
		return false
	}
	v4 := ip.To4()
	if v4 == nil {
		return false
	}
	if v4.IsLoopback() || v4.IsPrivate() || v4.IsLinkLocalUnicast() || v4.IsLinkLocalMulticast() || v4.IsMulticast() || v4.IsUnspecified() {
		return false
	}
	// Reject CGNAT 100.64.0.0/10
	if v4[0] == 100 && v4[1] >= 64 && v4[1] <= 127 {
		return false
	}
	return true
}

func resolveIPv4Resilient(ctx context.Context, host string) []string {
	cleanHost := strings.TrimSpace(host)
	if cleanHost == "" {
		return nil
	}
	if ip := net.ParseIP(cleanHost); ip != nil {
		return []string{ip.String()}
	}
	if strings.EqualFold(cleanHost, "localhost") {
		return []string{"127.0.0.1"}
	}

	now := time.Now()
	dnsCacheMu.RLock()
	if entry, ok := dnsCache[cleanHost]; ok && now.Before(entry.expiresAt) && len(entry.ips) > 0 {
		out := append([]string(nil), entry.ips...)
		dnsCacheMu.RUnlock()
		return out
	}
	dnsCacheMu.RUnlock()

	isTelegramHost := strings.HasSuffix(strings.ToLower(cleanHost), "telegram.org")
	subCtx, cancel := context.WithTimeout(ctx, 4500*time.Millisecond)
	defer cancel()

	type dnsResult struct {
		ips     []string
		trusted bool
	}
	resCh := make(chan dnsResult, 12)
	emit := func(list []string, trusted bool) {
		var clean []string
		seen := map[string]bool{}
		for _, s := range list {
			ip := net.ParseIP(strings.TrimSpace(s))
			if isValidPublicIPv4(ip) {
				v4 := ip.To4().String()
				if !seen[v4] {
					seen[v4] = true
					clean = append(clean, v4)
				}
			}
		}
		if len(clean) > 0 {
			select {
			case resCh <- dnsResult{ips: clean, trusted: trusted}:
			default:
			}
		}
	}

	var wg sync.WaitGroup

	// 1. Standard OS/Default resolver
	wg.Add(1)
	go func() {
		defer wg.Done()
		ips, err := net.DefaultResolver.LookupIP(subCtx, "ip4", cleanHost)
		if err != nil {
			return
		}
		strs := make([]string, 0, len(ips))
		for _, ip := range ips {
			strs = append(strs, ip.String())
		}
		emit(strs, !isTelegramHost)
	}()

	// 2. Termux resolv.conf + public UDP DNS (skip domestic DNS for telegram.org to avoid DNS poisoning)
	dnsServers := collectTermuxDNSServers()
	if isTelegramHost {
		dnsServers = []string{"1.1.1.1:53", "8.8.8.8:53"}
	}
	for _, ns := range dnsServers {
		nsAddr := ns
		wg.Add(1)
		go func() {
			defer wg.Done()
			r := &net.Resolver{
				PreferGo: true,
				Dial: func(dCtx context.Context, network, address string) (net.Conn, error) {
					d := net.Dialer{Timeout: 2500 * time.Millisecond}
					return d.DialContext(dCtx, "udp4", nsAddr)
				},
			}
			ips, err := r.LookupIP(subCtx, "ip4", cleanHost)
			if err != nil {
				return
			}
			strs := make([]string, 0, len(ips))
			for _, ip := range ips {
				strs = append(strs, ip.String())
			}
			emit(strs, !isTelegramHost)
		}()
	}

	// 3. DoH over literal IP (encrypted TLS bypasses UDP port 53 poisoning)
	dohEndpoints := []string{"https://223.5.5.5/resolve", "https://1.1.1.1/dns-query"}
	if isTelegramHost {
		dohEndpoints = []string{"https://1.1.1.1/dns-query"}
	}
	for _, ep := range dohEndpoints {
		dohEP := ep
		wg.Add(1)
		go func() {
			defer wg.Done()
			emit(queryDoHIPv4(subCtx, dohEP, cleanHost), true)
		}()
	}

	doneCh := make(chan struct{})
	go func() {
		wg.Wait()
		close(doneCh)
	}()

	var fallbackIPs []string
	var graceTimer <-chan time.Time
	for {
		select {
		case res := <-resCh:
			if res.trusted {
				cancel()
				dnsCacheMu.Lock()
				dnsCache[cleanHost] = dnsCacheEntry{
					ips:       res.ips,
					expiresAt: time.Now().Add(5 * time.Minute),
				}
				dnsCacheMu.Unlock()
				return res.ips
			}
			if len(fallbackIPs) == 0 {
				fallbackIPs = res.ips
				if graceTimer == nil {
					graceTimer = time.After(600 * time.Millisecond)
				}
			}
		case <-graceTimer:
			if len(fallbackIPs) > 0 {
				cancel()
				dnsCacheMu.Lock()
				dnsCache[cleanHost] = dnsCacheEntry{
					ips:       fallbackIPs,
					expiresAt: time.Now().Add(5 * time.Minute),
				}
				dnsCacheMu.Unlock()
				return fallbackIPs
			}
		case <-doneCh:
			for {
				select {
				case res := <-resCh:
					if res.trusted {
						dnsCacheMu.Lock()
						dnsCache[cleanHost] = dnsCacheEntry{
							ips:       res.ips,
							expiresAt: time.Now().Add(5 * time.Minute),
						}
						dnsCacheMu.Unlock()
						return res.ips
					}
					if len(fallbackIPs) == 0 {
						fallbackIPs = res.ips
					}
				default:
					if len(fallbackIPs) > 0 {
						dnsCacheMu.Lock()
						dnsCache[cleanHost] = dnsCacheEntry{
							ips:       fallbackIPs,
							expiresAt: time.Now().Add(5 * time.Minute),
						}
						dnsCacheMu.Unlock()
						return fallbackIPs
					}
					return nil
				}
			}
		case <-subCtx.Done():
			if len(fallbackIPs) > 0 {
				return fallbackIPs
			}
			return nil
		}
	}
}

func dialContextResilient(ctx context.Context, network, addr string) (net.Conn, error) {
	host, port, err := net.SplitHostPort(addr)
	baseDialer := &net.Dialer{
		Timeout:   6 * time.Second,
		KeepAlive: 30 * time.Second,
	}
	if err != nil {
		return baseDialer.DialContext(ctx, network, addr)
	}
	if ip := net.ParseIP(host); ip != nil {
		return baseDialer.DialContext(ctx, network, addr)
	}
	if strings.EqualFold(host, "localhost") {
		return baseDialer.DialContext(ctx, "tcp4", net.JoinHostPort("127.0.0.1", port))
	}

	ips := resolveIPv4Resilient(ctx, host)
	if len(ips) == 0 {
		// Last-resort direct dialer if host only has IPv6
		return baseDialer.DialContext(ctx, network, addr)
	}

	if len(ips) == 1 {
		conn, dErr := baseDialer.DialContext(ctx, "tcp4", net.JoinHostPort(ips[0], port))
		if dErr == nil {
			return conn, nil
		}
		return baseDialer.DialContext(ctx, network, addr)
	}

	maxDial := len(ips)
	if maxDial > 4 {
		maxDial = 4
	}
	type dialRes struct {
		conn net.Conn
		err  error
	}
	dialCtx, cancel := context.WithTimeout(ctx, 7*time.Second)
	defer cancel()

	ch := make(chan dialRes, maxDial)
	for i := 0; i < maxDial; i++ {
		target := net.JoinHostPort(ips[i], port)
		go func(t string) {
			d := net.Dialer{Timeout: 5500 * time.Millisecond, KeepAlive: 30 * time.Second}
			c, e := d.DialContext(dialCtx, "tcp4", t)
			select {
			case ch <- dialRes{conn: c, err: e}:
			default:
				if c != nil {
					_ = c.Close()
				}
			}
		}(target)
	}

	var firstErr error
	for i := 0; i < maxDial; i++ {
		select {
		case res := <-ch:
			if res.err == nil && res.conn != nil {
				cancel()
				go func(rem int) {
					for j := 0; j < rem; j++ {
						if extra, ok := <-ch; ok && extra.conn != nil {
							_ = extra.conn.Close()
						}
					}
				}(maxDial - 1 - i)
				return res.conn, nil
			}
			if firstErr == nil {
				firstErr = res.err
			}
		case <-dialCtx.Done():
			firstErr = dialCtx.Err()
			i = maxDial
		}
	}
	if firstErr != nil {
		return nil, firstErr
	}
	return baseDialer.DialContext(ctx, network, addr)
}

func matchesNoProxyList(host, noProxyRaw string) bool {
	if noProxyRaw == "" {
		return false
	}
	lowHost := strings.ToLower(strings.TrimSpace(host))
	for _, entry := range strings.Split(noProxyRaw, ",") {
		p := strings.ToLower(strings.TrimSpace(entry))
		if p == "" {
			continue
		}
		if p == "*" {
			return true
		}
		pNoDot := strings.TrimPrefix(p, ".")
		if lowHost == pNoDot || strings.HasSuffix(lowHost, "."+pNoDot) {
			return true
		}
	}
	return false
}

func resolveProxyFromStorageOrEnv(sm *StorageManager, req *http.Request) (*url.URL, error) {
	if req == nil || req.URL == nil {
		return nil, nil
	}
	host := req.URL.Hostname()
	if host == "127.0.0.1" || host == "::1" || strings.EqualFold(host, "localhost") {
		return nil, nil
	}
	if u, err := http.ProxyFromEnvironment(req); err == nil && u != nil {
		return u, nil
	}
	if sm == nil {
		return nil, nil
	}

	noProxy := sm.getEnv("NO_PROXY")
	if noProxy == "" {
		noProxy = sm.getEnv("no_proxy")
	}
	if matchesNoProxyList(host, noProxy) {
		return nil, nil
	}

	var keys []string
	if strings.EqualFold(req.URL.Scheme, "https") {
		keys = []string{"HTTPS_PROXY", "https_proxy", "ALL_PROXY", "all_proxy"}
	} else {
		keys = []string{"HTTP_PROXY", "http_proxy", "ALL_PROXY", "all_proxy"}
	}
	for _, k := range keys {
		raw := strings.TrimSpace(sm.getEnv(k))
		if raw == "" {
			continue
		}
		if !strings.Contains(raw, "://") {
			raw = "http://" + raw
		}
		if parsed, err := url.Parse(raw); err == nil && parsed.Host != "" {
			return parsed, nil
		}
	}
	return nil, nil
}

func newResilientHTTPClient(sm *StorageManager, timeout time.Duration, forceHTTP1 bool) *http.Client {
	if timeout <= 0 {
		timeout = 15 * time.Second
	}

	var tr *http.Transport
	if sm == nil {
		tr = &http.Transport{
			Proxy:                 http.ProxyFromEnvironment,
			DialContext:           dialContextResilient,
			MaxIdleConns:          32,
			MaxIdleConnsPerHost:   8,
			IdleConnTimeout:       60 * time.Second,
			TLSHandshakeTimeout:   8 * time.Second,
			ResponseHeaderTimeout: 0,
			ExpectContinueTimeout: 1 * time.Second,
			ForceAttemptHTTP2:     !forceHTTP1,
		}
		if forceHTTP1 {
			tr.TLSNextProto = make(map[string]func(authority string, c *tls.Conn) http.RoundTripper)
		}
	} else {
		// Keyed by pointer representation string -> use uintptr safely via fmt or store directly via sync.Map-like map
		tr = getOrCreateStorageTransport(sm, forceHTTP1)
	}
	return &http.Client{
		Timeout:   timeout,
		Transport: tr,
	}
}

var (
	storageTrMu sync.Mutex
	storageTr   = map[*StorageManager]*resilientTransportSet{}
)

func getOrCreateStorageTransport(sm *StorageManager, forceHTTP1 bool) *http.Transport {
	storageTrMu.Lock()
	defer storageTrMu.Unlock()
	set, ok := storageTr[sm]
	if !ok {
		set = &resilientTransportSet{
			http1: &http.Transport{
				Proxy:                 func(req *http.Request) (*url.URL, error) { return resolveProxyFromStorageOrEnv(sm, req) },
				DialContext:           dialContextResilient,
				MaxIdleConns:          32,
				MaxIdleConnsPerHost:   8,
				IdleConnTimeout:       60 * time.Second,
				TLSHandshakeTimeout:   8 * time.Second,
				ExpectContinueTimeout: 1 * time.Second,
				ForceAttemptHTTP2:     false,
				TLSNextProto:          make(map[string]func(authority string, c *tls.Conn) http.RoundTripper),
			},
			h2: &http.Transport{
				Proxy:                 func(req *http.Request) (*url.URL, error) { return resolveProxyFromStorageOrEnv(sm, req) },
				DialContext:           dialContextResilient,
				MaxIdleConns:          32,
				MaxIdleConnsPerHost:   8,
				IdleConnTimeout:       60 * time.Second,
				TLSHandshakeTimeout:   8 * time.Second,
				ExpectContinueTimeout: 1 * time.Second,
				ForceAttemptHTTP2:     true,
			},
		}
		storageTr[sm] = set
	}
	if forceHTTP1 {
		return set.http1
	}
	return set.h2
}
