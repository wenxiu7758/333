package main

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func withTempWorkspace(t *testing.T) string {
	t.Helper()
	origDir, err := os.Getwd()
	if err != nil {
		t.Fatalf("getwd: %v", err)
	}
	tmpDir := t.TempDir()
	if err := os.Chdir(tmpDir); err != nil {
		t.Fatalf("chdir temp: %v", err)
	}
	t.Cleanup(func() {
		_ = os.Chdir(origDir)
	})
	return tmpDir
}

func newIsolatedTestStorage(t *testing.T) *StorageManager {
	t.Helper()
	withTempWorkspace(t)
	sm := newStorageManager()
	t.Cleanup(func() {
		_ = sm.FlushSync()
	})
	return sm
}

func TestLoadEnvFilePrecedence(t *testing.T) {
	tmp := withTempWorkspace(t)
	homeDir := filepath.Join(tmp, "fakehome")
	if err := os.MkdirAll(homeDir, 0755); err != nil {
		t.Fatalf("mkdir home: %v", err)
	}
	t.Setenv("HOME", homeDir)
	t.Setenv("ADMIN_API_SECRET", "")
	t.Setenv("PORT", "")

	if err := os.WriteFile(filepath.Join(tmp, ".env"), []byte("PORT=3000\nexport ADMIN_API_SECRET=\"local-secret\"\n"), 0600); err != nil {
		t.Fatalf("write local env: %v", err)
	}
	if err := os.WriteFile(filepath.Join(homeDir, ".env"), []byte("ADMIN_API_SECRET=\"home-override\"\n"), 0600); err != nil {
		t.Fatalf("write home env: %v", err)
	}

	sm := &StorageManager{envMap: map[string]string{}}
	sm.loadEnvFile()

	if got := sm.getEnv("PORT"); got != "3000" {
		t.Fatalf("expected PORT=3000, got %q", got)
	}
	if got := sm.getEnv("ADMIN_API_SECRET"); got != "home-override" {
		t.Fatalf("expected ~/.env override 'home-override', got %q", got)
	}
}

func TestHealthAuthAndCORS(t *testing.T) {
	sm := newIsolatedTestStorage(t)
	t.Setenv("ADMIN_API_SECRET", "test-admin-secret")
	bm := newBookingManager(sm)
	hub := newHub(sm, bm)
	tm := newTelegramManager()
	handler := setupRoutes(hub, tm)

	// 1. /api/health returns Go-Authoritative
	req := httptest.NewRequest(http.MethodGet, "/api/health", nil)
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 on /api/health, got %d", rec.Code)
	}
	var health map[string]interface{}
	if err := json.Unmarshal(rec.Body.Bytes(), &health); err != nil {
		t.Fatalf("decode health: %v", err)
	}
	if health["engine"] != "Go-Authoritative" {
		t.Fatalf("expected Go-Authoritative engine, got %v", health["engine"])
	}

	// 2. Untrusted origin must NOT receive wildcard CORS on authenticated /api/admin/users
	untrustedReq := httptest.NewRequest(http.MethodGet, "/api/admin/users", nil)
	untrustedReq.Header.Set("Origin", "https://evil.example.com")
	untrustedRec := httptest.NewRecorder()
	handler.ServeHTTP(untrustedRec, untrustedReq)
	if untrustedRec.Header().Get("Access-Control-Allow-Origin") != "" {
		t.Fatalf("unexpected CORS header on untrusted admin request: %q", untrustedRec.Header().Get("Access-Control-Allow-Origin"))
	}
	if untrustedRec.Code != http.StatusForbidden {
		t.Fatalf("expected 403 for unauthenticated admin endpoint, got %d", untrustedRec.Code)
	}

	// 3. Trusted Capacitor origin receives origin + credentials
	capReq := httptest.NewRequest(http.MethodGet, "/api/health", nil)
	capReq.Header.Set("Origin", "capacitor://localhost")
	capRec := httptest.NewRecorder()
	handler.ServeHTTP(capRec, capReq)
	if got := capRec.Header().Get("Access-Control-Allow-Origin"); got != "capacitor://localhost" {
		t.Fatalf("expected capacitor://localhost CORS, got %q", got)
	}

	// 4. Whitelist -> Register -> Login -> Check Session roundtrip
	wlBody := strings.NewReader(`{"phones":["13800138000"]}`)
	wlReq := httptest.NewRequest(http.MethodPost, "/api/admin/whitelist/add", wlBody)
	wlReq.Header.Set("Content-Type", "application/json")
	wlReq.Header.Set("X-Admin-Secret", "test-admin-secret")
	wlRec := httptest.NewRecorder()
	handler.ServeHTTP(wlRec, wlReq)
	if wlRec.Code != http.StatusOK {
		t.Fatalf("whitelist add failed: %d %s", wlRec.Code, wlRec.Body.String())
	}

	regBody := strings.NewReader(`{"phone":"13800138000","password":"123456","nickname":"测试者"}`)
	regReq := httptest.NewRequest(http.MethodPost, "/api/auth/register", regBody)
	regReq.Header.Set("Content-Type", "application/json")
	regRec := httptest.NewRecorder()
	handler.ServeHTTP(regRec, regReq)
	var regResp map[string]interface{}
	if err := json.Unmarshal(regRec.Body.Bytes(), &regResp); err != nil {
		t.Fatalf("decode register: %v", err)
	}
	if ok, _ := regResp["success"].(bool); !ok {
		t.Fatalf("expected register success, got %v", regResp)
	}
	token, _ := regResp["sessionToken"].(string)
	if token == "" {
		t.Fatalf("expected non-empty sessionToken")
	}

	loginBody := strings.NewReader(`{"phone":"13800138000","password":"123456"}`)
	loginReq := httptest.NewRequest(http.MethodPost, "/api/auth/login", loginBody)
	loginReq.Header.Set("Content-Type", "application/json")
	loginRec := httptest.NewRecorder()
	handler.ServeHTTP(loginRec, loginReq)
	var loginResp map[string]interface{}
	if err := json.Unmarshal(loginRec.Body.Bytes(), &loginResp); err != nil {
		t.Fatalf("decode login: %v", err)
	}
	if ok, _ := loginResp["success"].(bool); !ok {
		t.Fatalf("expected login success, got %v", loginResp)
	}
}

func TestVoiceCORSAndSceneSwitchAutoHost(t *testing.T) {
	sm := newIsolatedTestStorage(t)
	bm := newBookingManager(sm)
	hub := newHub(sm, bm)
	tm := newTelegramManager()
	handler := setupRoutes(hub, tm)

	// 1. /api/voice/ endpoint allows public CORS for WebAudio gain playback
	voiceReq := httptest.NewRequest(http.MethodGet, "/api/voice/sample.webm", nil)
	voiceReq.Header.Set("Origin", "https://external.example.com")
	voiceRec := httptest.NewRecorder()
	handler.ServeHTTP(voiceRec, voiceReq)
	if got := voiceRec.Header().Get("Access-Control-Allow-Origin"); got != "*" {
		t.Fatalf("expected Access-Control-Allow-Origin '*' on /api/voice/, got %q", got)
	}

	// 2. Switching scenes while in an active room marks AutoManagedSeats and disconnects SocketID
	c := &WSConn{
		id:     "sock-switch-1",
		sendCh: make(chan wsFrame, 32),
	}
	hub.clientsMu.Lock()
	hub.clients[c.id] = c
	hub.clientsMu.Unlock()

	oldRoomID := "ROOM-ACTIVE-1"
	bs := createDefaultBoardState(oldRoomID, "yansan")
	bs.Phase = "playing"
	hub.roomMu.Lock()
	hub.sceneRooms[oldRoomID] = &SceneWaitingRoom{
		ID:         oldRoomID,
		GameType:   "yansan",
		SceneMode:  "yansan-5-10",
		Status:     "playing",
		MaxPlayers: 4,
		Players: []ScenePlayer{
			{ID: "u-switch-1", Name: "玩家甲", Seat: 0, Coins: 500, SocketID: c.id},
			{ID: "u-other-2", Name: "玩家乙", Seat: 1, Coins: 500, SocketID: "sock-other-2"},
		},
	}
	hub.rooms[oldRoomID] = &RoomState{
		ID:         oldRoomID,
		GameType:   "yansan",
		Status:     "playing",
		BoardState: bs,
		Players: []ScenePlayer{
			{ID: "u-switch-1", Name: "玩家甲", Seat: 0, Coins: 500, SocketID: c.id},
			{ID: "u-other-2", Name: "玩家乙", Seat: 1, Coins: 500, SocketID: "sock-other-2"},
		},
	}
	hub.roomMu.Unlock()

	hub.handleSceneJoin(c, map[string]interface{}{
		"gameType":  "mahjong",
		"sceneMode": "standard-6",
		"player": map[string]interface{}{
			"id":     "u-switch-1",
			"name":   "玩家甲",
			"coins":  float64(500),
			"rating": float64(1500),
		},
	})

	hub.roomMu.Lock()
	oldSceneRoom := hub.sceneRooms[oldRoomID]
	oldAuthRoom := hub.rooms[oldRoomID]
	hub.roomMu.Unlock()

	if oldSceneRoom == nil || !oldSceneRoom.Players[0].IsAutoManaged || !oldSceneRoom.Players[0].IsDisconnected || oldSceneRoom.Players[0].SocketID != "" {
		t.Fatalf("expected old sceneRoom player 0 disconnected & auto-managed with cleared socketId, got %+v", oldSceneRoom)
	}
	if oldAuthRoom == nil || oldAuthRoom.BoardState == nil || !oldAuthRoom.BoardState.AutoManagedSeats[0] {
		t.Fatalf("expected AutoManagedSeats[0] = true on auth room after scene switch")
	}
	if !oldAuthRoom.Players[0].IsAutoManaged || oldAuthRoom.Players[0].SocketID != "" {
		t.Fatalf("expected auth room player 0 synced as auto-managed with empty socketId, got %+v", oldAuthRoom.Players[0])
	}
}

func TestTelegramTxtExportAndSendDocument(t *testing.T) {
	_ = withTempWorkspace(t)
	if err := os.MkdirAll("data", 0755); err != nil {
		t.Fatalf("mkdir data: %v", err)
	}

	mockTG := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if strings.Contains(r.URL.Path, "/sendDocument") {
			if err := r.ParseMultipartForm(1 << 20); err != nil {
				w.WriteHeader(http.StatusBadRequest)
				_, _ = w.Write([]byte(`{"ok":false,"description":"bad multipart"}`))
				return
			}
			chat := r.FormValue("chat_id")
			if chat == "" {
				w.WriteHeader(http.StatusBadRequest)
				_, _ = w.Write([]byte(`{"ok":false,"description":"missing chat_id"}`))
				return
			}
			file, _, err := r.FormFile("document")
			if err != nil {
				w.WriteHeader(http.StatusBadRequest)
				_, _ = w.Write([]byte(`{"ok":false,"description":"missing document"}`))
				return
			}
			defer file.Close()
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{"ok":true,"result":{"message_id":123}}`))
			return
		}
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"ok":true}`))
	}))
	defer mockTG.Close()

	if err := os.WriteFile(".env", []byte(fmt.Sprintf("TELEGRAM_BOT_TOKEN=\"123456:ABC-DEF1234abcd\"\nTELEGRAM_API_BASE=\"%s\"\n", mockTG.URL)), 0600); err != nil {
		t.Fatalf("write env: %v", err)
	}

	sm := newStorageManager()
	tm := newTelegramManager()

	db := defaultDatabase()
	db.Profiles["u-1"] = &UserProfile{
		ID:    "u-1",
		Name:  "测试棋手",
		Phone: "13812345678",
		Coins: 8888,
		Level: 3,
	}

	exp := exportPlayersPointsTxt(db)
	if !strings.HasPrefix(exp.TxtContent, "\uFEFF") {
		t.Fatalf("expected UTF-8 BOM prefix in TXT export")
	}

	ok := tm.notifyPointsTxtWithExport(sm, "单元测试导出TXT", exp, "99988877", 5*time.Second)
	if !ok {
		t.Fatalf("expected notifyPointsTxtWithExport to succeed against mock telegram server")
	}
}

func TestStorageEnvReloadCleanCache(t *testing.T) {
	withTempWorkspace(t)
	if err := os.WriteFile(".env", []byte("TELEGRAM_API_BASE=\"https://first.example.com\"\n"), 0600); err != nil {
		t.Fatalf("write env 1: %v", err)
	}
	sm := newStorageManager()
	if got := getTelegramAPIBase(sm); got != "https://first.example.com" {
		t.Fatalf("expected first.example.com, got %q", got)
	}

	// Overwrite .env without TELEGRAM_API_BASE to verify envMap is fully replaced rather than stale-merged
	if err := os.WriteFile(".env", []byte("PORT=3000\n"), 0600); err != nil {
		t.Fatalf("write env 2: %v", err)
	}
	sm.loadEnvFile()
	if got := getTelegramAPIBase(sm); got != "https://api.telegram.org" {
		t.Fatalf("expected default https://api.telegram.org after removal from .env, got %q", got)
	}
}

func TestBookingShanghaiTimezone(t *testing.T) {
	// Verify 06:00 cycle cutoff calculation uses Asia/Shanghai regardless of host timezone
	utcMorning := time.Date(2026, 11, 27, 2, 0, 0, 0, time.UTC) // 10:00 AM Beijing time
	cycleKey, cutoffMs, dateStr := getLatest0600CycleCutoff(utcMorning)
	if dateStr != "2026-11-27" || !strings.HasSuffix(cycleKey, "_0600") {
		t.Fatalf("expected 2026-11-27_0600, got key=%q date=%q", cycleKey, dateStr)
	}
	_ = cutoffMs
}

func TestTelegramWebhookDirectMultipartTxtFallback(t *testing.T) {
	sm := newIsolatedTestStorage(t)
	if err := os.MkdirAll("data", 0755); err != nil {
		t.Fatalf("mkdir data: %v", err)
	}

	// Failing mock Telegram API server (simulates blocked/failing outbound sendDocument on Termux)
	failingTG := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusBadGateway)
		_, _ = w.Write([]byte(`{"ok":false,"description":"upstream unavailable"}`))
	}))
	defer failingTG.Close()

	if err := os.WriteFile(".env", []byte(fmt.Sprintf("TELEGRAM_BOT_TOKEN=\"123456:ABC-DEF1234abcd\"\nTELEGRAM_API_BASE=\"%s\"\nADMIN_USERNAMES=\"adminboss\"\n", failingTG.URL)), 0600); err != nil {
		t.Fatalf("write env: %v", err)
	}
	sm.loadEnvFile()
	_ = sm.WithDBWrite(func(db *DatabaseSchema) bool {
		db.Profiles["u-1"] = &UserProfile{
			ID:       "u-1",
			Name:     "888",
			Phone:    "13812345678",
			Coins:    5105,
			Level:    3,
			Password: "hashed_password",
		}
		return true
	})

	bm := newBookingManager(sm)
	hub := newHub(sm, bm)
	tm := newTelegramManager()
	handler := setupRoutes(hub, tm)

	// 1. Outbound failure MUST return false (never falsely report attachment delivery)
	var exp exportedPointsTxt
	sm.WithDBRead(func(db *DatabaseSchema) {
		exp = exportPlayersPointsTxt(db)
	})
	ok, errMsg := tm.notifyPointsTxtWithExportDetailed(sm, "test failure", exp, "123456789", 2*time.Second)
	if ok || errMsg == "" {
		t.Fatalf("expected notifyPointsTxtWithExportDetailed to return false when sendDocument fails, got ok=%v err=%q", ok, errMsg)
	}

	// 2. Webhook /exporttxt MUST respond directly with multipart/form-data sendDocument + TXT attachment
	whBody := strings.NewReader(`{"update_id":9001,"message":{"message_id":1,"from":{"id":123456789,"username":"adminboss"},"chat":{"id":123456789,"type":"private"},"text":"📄 玩家积分TXT榜单"}}`)
	req := httptest.NewRequest(http.MethodPost, "/api/telegram/webhook", whBody)
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 OK from webhook, got %d: %s", rec.Code, rec.Body.String())
	}
	ct := rec.Header().Get("Content-Type")
	if !strings.HasPrefix(ct, "multipart/form-data") {
		t.Fatalf("expected multipart/form-data webhook response when outbound sendDocument fails, got %q body=%s", ct, rec.Body.String())
	}

	// Parse the multipart webhook response just like Telegram's server does
	parseReq := &http.Request{
		Method: http.MethodPost,
		Header: http.Header{"Content-Type": []string{ct}},
		Body:   rec.Result().Body,
	}
	if err := parseReq.ParseMultipartForm(4 << 20); err != nil {
		t.Fatalf("ParseMultipartForm on webhook response: %v", err)
	}
	if got := parseReq.FormValue("method"); got != "sendDocument" {
		t.Fatalf("expected method=sendDocument, got %q", got)
	}
	if got := parseReq.FormValue("chat_id"); got != "123456789" {
		t.Fatalf("expected chat_id=123456789, got %q", got)
	}
	if got := parseReq.FormValue("caption"); !strings.Contains(got, "13812345678") {
		t.Fatalf("expected caption to contain leaderboard entry, got %q", got)
	}
	file, fh, err := parseReq.FormFile("document")
	if err != nil {
		t.Fatalf("expected document file part in webhook multipart response: %v", err)
	}
	defer file.Close()
	if !strings.HasSuffix(fh.Filename, ".txt") {
		t.Fatalf("expected .txt filename, got %q", fh.Filename)
	}
	rawTxt := make([]byte, 4096)
	n, _ := file.Read(rawTxt)
	if !strings.Contains(string(rawTxt[:n]), "13812345678") || !strings.Contains(string(rawTxt[:n]), "5,105") {
		t.Fatalf("unexpected TXT attachment content: %q", string(rawTxt[:n]))
	}
}

func makeTestCard(id string, rank int, suit string) Card {
	return Card{
		ID:      id,
		Rank:    rank,
		Suit:    suit,
		Label:   fmt.Sprintf("%d", rank),
		SuitVal: 1,
		IsRed:   suit == "♥" || suit == "♦",
	}
}

func TestBooking0600GraceAfterPartialCarriageSettlement(t *testing.T) {
	sm := newIsolatedTestStorage(t)
	_ = sm.WithDBWrite(func(db *DatabaseSchema) bool {
		db.Profiles["u-bk-1"] = &UserProfile{ID: "u-bk-1", Name: "预约测试", Phone: "13800138999", Coins: 5000, Rating: 1500, Level: 3}
		return true
	})
	bm := newBookingManager(sm)
	cycleKey, cutoffMs, _ := getLatest0600CycleCutoff(time.Now().In(shanghaiZone))

	car := &ServerMultiBookingCarriage{
		CarriageID:     "four-booking-c1-g1",
		CarriageNumber: 1,
		GroupIndex:     1,
		SceneMode:      "four-booking",
		SeatOccupants: map[string]*BookingSeatOccupant{
			"东": {Seat: "东", PlayerID: "u-bk-1", PlayerName: "预约测试"},
		},
		PlayerProgress: map[string]*ServerPlayerCarriageProgress{
			"u-bk-1": {
				PlayerID:        "u-bk-1",
				SelectedSeat:    "东",
				SettledCycleKey: cycleKey, // Simulate carriage already settled earlier in the same 06:00 cycle
			},
		},
		Tables: []*ServerMultiBookingTable{
			{
				TableIndex: 1,
				SeatCards: map[string][]Card{
					"东": createTest13Cards(0),
					"南": createTest13Cards(13),
					"西": createTest13Cards(26),
					"北": createTest13Cards(39),
				},
				SeatSubmissions: map[string]ServerTableSeatSubmission{
					"东": {
						PlayerID:        "u-bk-1",
						PlayerName:      "预约测试",
						PlayerSeat:      "东",
						SubmittedAt:     cutoffMs - 10000,
						SettledCycleKey: cycleKey, // Table 1 already settled
						PlayerHand:      BookingSubmittedHand{Front: createTest13Cards(0)[:3], Mid: createTest13Cards(0)[3:8], Back: createTest13Cards(0)[8:13]},
					},
				},
			},
			{
				TableIndex: 2,
				SeatCards: map[string][]Card{
					"东": createTest13Cards(0),
					"南": createTest13Cards(13),
					"西": createTest13Cards(26),
					"北": createTest13Cards(39),
				},
				SeatSubmissions: map[string]ServerTableSeatSubmission{
					"东": {
						PlayerID:          "u-bk-1",
						PlayerName:        "预约测试",
						PlayerSeat:        "东",
						SubmittedAt:       cutoffMs + 15000,
						GraceFor0600Cycle: cycleKey, // Submitted in 60s grace window
						PlayerHand:        BookingSubmittedHand{Front: createTest13Cards(0)[:3], Mid: createTest13Cards(0)[3:8], Back: createTest13Cards(0)[8:13]},
					},
				},
			},
		},
	}

	st := &ServerBookingStore{
		Carriages:             map[string]*ServerMultiBookingCarriage{car.CarriageID: car},
		UserSettlementHistory: map[string][]BookingSettlementRecord{},
		UserCurrentCarriage:   map[string]int{},
		UserCurrentCarriageID: map[string]string{},
		PredealtPool:          map[string][]PredealtCarriageUnit{},
	}

	notifs := run0600SweepLocked(bm, st, "", "u-bk-1")
	if len(notifs) != 1 || notifs[0].Record.SettledTablesCount != 1 {
		t.Fatalf("expected Table 2 grace submission to settle independently (count=1), got %+v", notifs)
	}
	if car.Tables[1].SeatSubmissions["东"].SettledCycleKey != cycleKey {
		t.Fatalf("expected Table 2 SettledCycleKey=%q, got %q", cycleKey, car.Tables[1].SeatSubmissions["东"].SettledCycleKey)
	}
}

func createTest13Cards(offset int) []Card {
	suits := []string{"♠", "♥", "♣", "♦"}
	out := make([]Card, 13)
	for i := 0; i < 13; i++ {
		idx := offset + i
		rank := (idx % 13) + 2
		suit := suits[(idx/13)%4]
		out[i] = makeTestCard(fmt.Sprintf("c-%d-%d", offset, i), rank, suit)
	}
	return out
}

func TestYansanQianggongMidHandRejection(t *testing.T) {
	withTempWorkspace(t)
	sm := newStorageManager()
	bm := newBookingManager(sm)
	hub := newHub(sm, bm)

	c := &WSConn{id: "sock-ys-1", sendCh: make(chan wsFrame, 16)}
	init0 := append([]Card{makeTestCard("s3", 3, "♠"), makeTestCard("sA", 14, "♠")}, createTest13Cards(0)[:11]...)
	// Current hand only has 12 cards (seat 0 already played a card)
	cur0 := append([]Card{}, init0[1:]...)
	cur0 = append([]Card{makeTestCard("s3", 3, "♠"), makeTestCard("sA", 14, "♠")}, init0[2:12]...) // 12 cards

	bs := createDefaultBoardState("ROOM-YS-1", "yansan")
	bs.Phase = "playing"
	bs.HandsCount = []int{12, 13, 13, 13}
	room := &RoomState{
		ID:         "ROOM-YS-1",
		GameType:   "yansan",
		Status:     "playing",
		BoardState: bs,
		Deal: &RoomDeal{
			StarterSeat:      1,
			InitialSeatCards: [][]Card{init0, createTest13Cards(13), createTest13Cards(26), createTest13Cards(39)},
			SeatCards: map[int][]Card{
				0: cur0,
				1: createTest13Cards(13),
				2: createTest13Cards(26),
				3: createTest13Cards(39),
			},
		},
	}

	hub.roomMu.Lock()
	handleYansanGameMove(hub.ctx, c, room, 0, "qianggong", nil, map[string]interface{}{"action": "qianggong", "seat": 0})
	hub.roomMu.Unlock()

	if bs.ExtraState.IsQiangGongActive {
		t.Fatalf("expected mid-hand qianggong after playing a card to be rejected")
	}
	if bs.HandsCount[0] != 12 {
		t.Fatalf("expected HandsCount[0] to remain 12, got %d", bs.HandsCount[0])
	}
}

func TestMahjongDrawClearsStaleDiscard(t *testing.T) {
	withTempWorkspace(t)
	sm := newStorageManager()
	bm := newBookingManager(sm)
	hub := newHub(sm, bm)

	c1 := &WSConn{id: "sock-mj-1", sendCh: make(chan wsFrame, 16)}
	c2 := &WSConn{id: "sock-mj-2", sendCh: make(chan wsFrame, 16)}

	discSeat := 0
	discTile := MahjongTile{ID: "wan-5-0", Type: "wan", Value: 5, Text: "五万", DiscardBy: &discSeat}
	bs := createDefaultBoardState("ROOM-MJ-1", "mahjong")
	bs.Phase = "playing"
	bs.TurnSeat = 1
	bs.HandsCount = []int{13, 13, 13, 13}
	bs.ExtraState.LastDiscarded = &discTile
	bs.ExtraState.MahjongDiscards = []MahjongTile{discTile}

	s1Hand := make([]MahjongTile, 13)
	s2Hand := make([]MahjongTile, 13)
	for i := 0; i < 13; i++ {
		s1Hand[i] = MahjongTile{ID: fmt.Sprintf("tiao-%d-0", (i%9)+1), Type: "tiao", Value: (i % 9) + 1, Text: "条"}
		s2Hand[i] = MahjongTile{ID: fmt.Sprintf("tong-%d-0", (i%9)+1), Type: "tong", Value: (i % 9) + 1, Text: "筒"}
	}
	s2Hand[0] = MahjongTile{ID: "wan-5-1", Type: "wan", Value: 5, Text: "五万"}
	s2Hand[1] = MahjongTile{ID: "wan-5-2", Type: "wan", Value: 5, Text: "五万"}

	room := &RoomState{
		ID:         "ROOM-MJ-1",
		GameType:   "mahjong",
		Status:     "playing",
		TurnSeat:   1,
		BoardState: bs,
		Deal: &RoomDeal{
			MahjongSeatCards: map[int][]MahjongTile{0: make([]MahjongTile, 13), 1: s1Hand, 2: s2Hand, 3: make([]MahjongTile, 13)},
			RemainingWall:    []MahjongTile{{ID: "wan-9-0", Type: "wan", Value: 9, Text: "九万"}},
		},
	}

	hub.roomMu.Lock()
	handleMahjongGameMove(hub.ctx, c1, room, 1, "draw", map[string]interface{}{"action": "draw", "seat": 1})
	if bs.ExtraState.LastDiscarded != nil || bs.ExtraState.ClaimWindow != nil {
		hub.roomMu.Unlock()
		t.Fatalf("expected draw to clear LastDiscarded and ClaimWindow")
	}
	handleMahjongGameMove(hub.ctx, c2, room, 2, "peng", map[string]interface{}{
		"action": "peng",
		"seat":   2,
		"tile":   map[string]interface{}{"id": "wan-5-0", "type": "wan", "value": 5, "text": "五万"},
	})
	hub.roomMu.Unlock()

	if len(room.Deal.MahjongSeatCards[1]) != 14 {
		t.Fatalf("expected seat 1 hand to stay at 14 after stale peng rejection, got %d", len(room.Deal.MahjongSeatCards[1]))
	}
}

func TestShisanshuiTwoDeckSpecialHandsAndTimer(t *testing.T) {
	// 1. three_quads with 5-of-a-kind + two 4-of-a-kind
	hQuads := []Card{
		makeTestCard("q1", 14, "♠"), makeTestCard("q2", 14, "♥"), makeTestCard("q3", 14, "♣"), makeTestCard("q4", 14, "♦"), makeTestCard("q5", 14, "♠"),
		makeTestCard("k1", 13, "♠"), makeTestCard("k2", 13, "♥"), makeTestCard("k3", 13, "♣"), makeTestCard("k4", 13, "♦"),
		makeTestCard("n1", 9, "♠"), makeTestCard("n2", 9, "♥"), makeTestCard("n3", 9, "♣"), makeTestCard("n4", 9, "♦"),
	}
	if sp := detectSSSSpecialHand(hQuads); sp == nil || sp.Type != "three_quads" {
		t.Fatalf("expected three_quads for 5+4+4 hand, got %+v", sp)
	}

	// 2. 6-8 of same rank in 8-player mode must NOT trigger special hands; must split into 3-5-5
	hSeven := []Card{
		makeTestCard("a1", 10, "♠"), makeTestCard("a2", 10, "♥"), makeTestCard("a3", 10, "♣"), makeTestCard("a4", 10, "♦"),
		makeTestCard("a5", 10, "♠"), makeTestCard("a6", 10, "♥"), makeTestCard("a7", 10, "♣"),
		makeTestCard("b1", 6, "♠"), makeTestCard("b2", 6, "♥"),
		makeTestCard("c1", 4, "♠"), makeTestCard("c2", 4, "♥"),
		makeTestCard("d1", 2, "♠"), makeTestCard("d2", 2, "♥"),
	}
	if sp := detectSSSSpecialHand(hSeven); sp != nil {
		t.Fatalf("expected nil special hand for 7+2+2+2 hand (must split 3-5-5), got %+v", sp)
	}
	laySeven := autoArrangeThirteen(hSeven)
	if laySeven.SpecialHand != nil || len(laySeven.Head) != 3 || len(laySeven.Mid) != 5 || len(laySeven.Tail) != 5 || isFoulHand(laySeven.Head, laySeven.Mid, laySeven.Tail) {
		t.Fatalf("expected valid non-foul 3-5-5 layout for 7-of-a-kind hand, got %+v", laySeven)
	}

	hSix := []Card{
		makeTestCard("a1", 12, "♠"), makeTestCard("a2", 12, "♥"), makeTestCard("a3", 12, "♣"), makeTestCard("a4", 12, "♦"),
		makeTestCard("a5", 12, "♠"), makeTestCard("a6", 12, "♥"),
		makeTestCard("b1", 7, "♠"), makeTestCard("b2", 7, "♥"),
		makeTestCard("c1", 5, "♠"), makeTestCard("c2", 5, "♥"),
		makeTestCard("d1", 3, "♠"), makeTestCard("d2", 3, "♥"),
		makeTestCard("s1", 2, "♣"),
	}
	if sp := detectSSSSpecialHand(hSix); sp != nil {
		t.Fatalf("expected nil special hand for 6+2+2+2+1 hand (must split 3-5-5), got %+v", sp)
	}
	laySix := autoArrangeThirteen(hSix)
	if laySix.SpecialHand != nil || len(laySix.Head) != 3 || len(laySix.Mid) != 5 || len(laySix.Tail) != 5 || isFoulHand(laySix.Head, laySix.Mid, laySix.Tail) {
		t.Fatalf("expected valid non-foul 3-5-5 layout for 6-of-a-kind hand, got %+v", laySix)
	}

	hEight := []Card{
		makeTestCard("e1", 9, "♠"), makeTestCard("e2", 9, "♥"), makeTestCard("e3", 9, "♣"), makeTestCard("e4", 9, "♦"),
		makeTestCard("e5", 9, "♠"), makeTestCard("e6", 9, "♥"), makeTestCard("e7", 9, "♣"), makeTestCard("e8", 9, "♦"),
		makeTestCard("f1", 5, "♠"), makeTestCard("f2", 5, "♥"), makeTestCard("f3", 5, "♣"),
		makeTestCard("g1", 3, "♠"), makeTestCard("g2", 2, "♦"),
	}
	if sp := detectSSSSpecialHand(hEight); sp != nil {
		t.Fatalf("expected nil special hand for 8-of-a-kind hand (must split 3-5-5), got %+v", sp)
	}
	layEight := autoArrangeThirteen(hEight)
	if layEight.SpecialHand != nil || len(layEight.Head) != 3 || len(layEight.Mid) != 5 || len(layEight.Tail) != 5 || isFoulHand(layEight.Head, layEight.Mid, layEight.Tail) {
		t.Fatalf("expected valid non-foul 3-5-5 layout for 8-of-a-kind hand, got %+v", layEight)
	}
	prepEight := prepareSSSPlayer(0, "p0", ShisanshuiSubmission{
		Seat:  0,
		Tiers: &SSSTiers{Head: layEight.Head, Mid: layEight.Mid, Tail: layEight.Tail},
	})
	prepOther := prepareSSSPlayer(1, "p1", ShisanshuiSubmission{
		Seat: 1,
		Tiers: &SSSTiers{
			Head: []Card{makeTestCard("o1", 7, "♠"), makeTestCard("o2", 4, "♥"), makeTestCard("o3", 2, "♣")},
			Mid:  []Card{makeTestCard("o4", 11, "♠"), makeTestCard("o5", 11, "♦"), makeTestCard("o6", 8, "♥"), makeTestCard("o7", 6, "♣"), makeTestCard("o8", 3, "♦")},
			Tail: []Card{makeTestCard("o9", 14, "♠"), makeTestCard("o10", 14, "♥"), makeTestCard("o11", 13, "♣"), makeTestCard("o12", 13, "♦"), makeTestCard("o13", 10, "♠")},
		},
	})
	if prepEight.isSpecial || prepEight.isFoul {
		t.Fatalf("expected 8-of-a-kind 3-5-5 submission not to be special or foul")
	}
	netW, _, _, _ := compareTwoSSSPlayers(prepEight, prepOther)
	if netW <= 0 {
		t.Fatalf("expected 8-of-a-kind split into 3-5-5 tiers to score positively against normal hand, got %d", netW)
	}

	// 3. Valid distinct five_pairs_one_triplet (3+2+2+2+2+2) and six_and_half_pairs (2+2+2+2+2+2+1) still work
	hValidFiveOne := []Card{
		makeTestCard("a1", 10, "♠"), makeTestCard("a2", 10, "♥"), makeTestCard("a3", 10, "♣"),
		makeTestCard("b1", 8, "♠"), makeTestCard("b2", 8, "♥"),
		makeTestCard("c1", 6, "♠"), makeTestCard("c2", 6, "♥"),
		makeTestCard("d1", 4, "♠"), makeTestCard("d2", 4, "♥"),
		makeTestCard("e1", 3, "♠"), makeTestCard("e2", 3, "♥"),
		makeTestCard("f1", 2, "♠"), makeTestCard("f2", 2, "♥"),
	}
	if sp := detectSSSSpecialHand(hValidFiveOne); sp == nil || sp.Type != "five_pairs_one_triplet" {
		t.Fatalf("expected five_pairs_one_triplet for 3+2+2+2+2+2 hand, got %+v", sp)
	}
	hValidSixHalf := []Card{
		makeTestCard("a1", 12, "♠"), makeTestCard("a2", 12, "♥"),
		makeTestCard("b1", 9, "♠"), makeTestCard("b2", 9, "♥"),
		makeTestCard("c1", 7, "♠"), makeTestCard("c2", 7, "♥"),
		makeTestCard("d1", 5, "♠"), makeTestCard("d2", 5, "♥"),
		makeTestCard("e1", 4, "♠"), makeTestCard("e2", 4, "♥"),
		makeTestCard("f1", 3, "♠"), makeTestCard("f2", 3, "♥"),
		makeTestCard("s1", 2, "♣"),
	}
	if sp := detectSSSSpecialHand(hValidSixHalf); sp == nil || sp.Type != "six_and_half_pairs" {
		t.Fatalf("expected six_and_half_pairs for 2+2+2+2+2+2+1 hand, got %+v", sp)
	}

	// 4. Partial submission must not reset LastTurnTs
	withTempWorkspace(t)
	sm := newStorageManager()
	bm := newBookingManager(sm)
	hub := newHub(sm, bm)
	hand0 := createTest13Cards(0)
	bs := createDefaultBoardState("ROOM-SSS-1", "shisanshui")
	bs.Phase = "playing"
	initialTurnTs := int64(1000000)
	room := &RoomState{
		ID:         "ROOM-SSS-1",
		GameType:   "shisanshui",
		MaxPlayers: 4,
		Status:     "playing",
		LastTurnTs: initialTurnTs,
		BoardState: bs,
		Deal:       &RoomDeal{SeatCards: map[int][]Card{0: hand0, 1: createTest13Cards(13), 2: createTest13Cards(26), 3: createTest13Cards(39)}},
	}
	hub.roomMu.Lock()
	handleShisanshuiGameMove(hub.ctx, nil, room, 0, map[string]interface{}{
		"rawTiers": map[string]interface{}{
			"front": hand0[:3],
			"mid":   hand0[3:8],
			"back":  hand0[8:13],
		},
	})
	hub.roomMu.Unlock()
	if room.LastTurnTs != initialTurnTs {
		t.Fatalf("expected partial shisanshui submission not to reset LastTurnTs, got %d vs %d", room.LastTurnTs, initialTurnTs)
	}
}

func TestWsSessionAuthAndRoomSanitization(t *testing.T) {
	sm := newIsolatedTestStorage(t)
	_ = sm.WithDBWrite(func(db *DatabaseSchema) bool {
		db.Profiles["u-auth-1"] = &UserProfile{
			ID:           "u-auth-1",
			Name:         "认证玩家",
			Phone:        "13800138111",
			Password:     hashPasswordGo("123456"),
			SessionToken: "tok-secret-xyz",
			Coins:        5000,
			Rating:       1800,
		}
		db.AuthorizedPhones = []string{"13800138111"}
		return true
	})
	bm := newBookingManager(sm)
	hub := newHub(sm, bm)
	tm := newTelegramManager()
	handler := setupRoutes(hub, tm)

	// 1. check-session with empty sessionToken for passworded user must fail
	csReq := httptest.NewRequest(http.MethodPost, "/api/auth/check-session", strings.NewReader(`{"userId":"u-auth-1","sessionToken":""}`))
	csReq.Header.Set("Content-Type", "application/json")
	csRec := httptest.NewRecorder()
	handler.ServeHTTP(csRec, csReq)
	var csResp map[string]interface{}
	if err := json.Unmarshal(csRec.Body.Bytes(), &csResp); err != nil {
		t.Fatalf("decode check-session: %v", err)
	}
	if valid, _ := csResp["valid"].(bool); valid {
		t.Fatalf("expected empty sessionToken to fail check-session, got %v", csResp)
	}

	// 2. scene_join without valid sessionToken targeting registered user must be rejected
	c := &WSConn{id: "sock-impersonate", sendCh: make(chan wsFrame, 16)}
	hub.handleSceneJoin(c, map[string]interface{}{
		"gameType":  "yansan",
		"sceneMode": "yansan-5-10",
		"player": map[string]interface{}{
			"id":   "u-auth-1",
			"name": "认证玩家",
		},
	})
	select {
	case f := <-c.sendCh:
		var msg map[string]interface{}
		_ = json.Unmarshal(f.data, &msg)
		if msg["type"] != "scene_join_rejected" || msg["reason"] != "invalid_session" {
			t.Fatalf("expected scene_join_rejected invalid_session, got %v", msg)
		}
	default:
		t.Fatalf("expected rejection frame on unauthenticated scene_join")
	}

	// 3. buildSanitizedRoomsListLocked must mask ShisanshuiSubmissions tiers
	bs := createDefaultBoardState("ROOM-MASK-1", "shisanshui")
	bs.Phase = "playing"
	bs.ShisanshuiSubmissions["0"] = ShisanshuiSubmission{
		Seat: 0,
		Tiers: &SSSTiers{
			Head: createTest13Cards(0)[:3],
			Mid:  createTest13Cards(0)[3:8],
			Tail: createTest13Cards(0)[8:13],
		},
	}
	hub.roomMu.Lock()
	hub.rooms["ROOM-MASK-1"] = &RoomState{ID: "ROOM-MASK-1", GameType: "shisanshui", Status: "playing", BoardState: bs}
	safeRooms := hub.buildSanitizedRoomsListLocked()
	hub.roomMu.Unlock()

	var maskRoom map[string]interface{}
	for _, sr := range safeRooms {
		if sr["id"] == "ROOM-MASK-1" {
			maskRoom = sr
			break
		}
	}
	if maskRoom == nil {
		t.Fatalf("expected ROOM-MASK-1 in sanitized list, got %d rooms", len(safeRooms))
	}
	sanBS, ok := maskRoom["boardState"].(*AuthoritativeBoardState)
	if !ok || sanBS == nil || !sanBS.ShisanshuiSubmissions["0"].Hidden || sanBS.ShisanshuiSubmissions["0"].Tiers != nil {
		t.Fatalf("expected ShisanshuiSubmissions[0] to be masked in lobby list, got %+v", maskRoom["boardState"])
	}
}

func TestRoomCapacityAndMidGameJoinProtection(t *testing.T) {
	sm := newIsolatedTestStorage(t)
	bm := newBookingManager(sm)
	hub := newHub(sm, bm)
	_ = sm.WithDBWrite(func(db *DatabaseSchema) bool {
		db.Profiles["p-1"] = &UserProfile{ID: "p-1", Name: "P1", Coins: 5000, SessionToken: "tok-1"}
		db.Profiles["p-2"] = &UserProfile{ID: "p-2", Name: "P2", Coins: 5000, SessionToken: "tok-2"}
		db.Profiles["p-3"] = &UserProfile{ID: "p-3", Name: "P3", Coins: 5000, SessionToken: "tok-3"}
		db.Profiles["p-4"] = &UserProfile{ID: "p-4", Name: "P4", Coins: 5000, SessionToken: "tok-4"}
		db.Profiles["p-5"] = &UserProfile{ID: "p-5", Name: "P5", Coins: 5000, SessionToken: "tok-5"}
		db.Profiles["p-9"] = &UserProfile{ID: "p-9", Name: "P9", Coins: 5000, SessionToken: "tok-9"}
		return true
	})

	rMahjong := &SceneWaitingRoom{
		ID:        "MJ-1",
		GameType:  "mahjong",
		SceneMode: "standard-6",
		MaxPlayers: 4,
		Status:    "playing",
		Players: []ScenePlayer{
			{ID: "p-1", Name: "P1", Seat: 0},
			{ID: "p-2", Name: "P2", Seat: 1},
			{ID: "p-3", Name: "P3", Seat: 2},
			{ID: "p-4", Name: "P4", Seat: 3},
		},
	}
	hub.roomMu.Lock()
	hub.sceneRooms["MJ-1"] = rMahjong
	hub.roomMu.Unlock()
	stats := hub.getSceneWaitingStats()

	stMJ := stats["standard-6"]
	if stMJ == nil || !stMJ.IsInGame || stMJ.IsJoinable || stMJ.WaitingCount != 0 {
		t.Fatalf("expected standard-6 stats to show in-game and not joinable, got %+v", stMJ)
	}

	r8 := &SceneWaitingRoom{
		ID:        "SSS-8",
		GameType:  "shisanshui",
		SceneMode: "eight-realtime",
		MaxPlayers: 8,
		Status:    "playing",
		Players: []ScenePlayer{
			{ID: "p-1", Name: "P1", Seat: 0},
			{ID: "p-2", Name: "P2", Seat: 1},
			{ID: "p-3", Name: "P3", Seat: 2},
			{ID: "p-4", Name: "P4", Seat: 3},
			{ID: "p-5", Name: "P5", Seat: 4},
			{ID: "p-9", Name: "P9", Seat: 5},
		},
	}
	hub.roomMu.Lock()
	hub.sceneRooms["SSS-8"] = r8
	hub.roomMu.Unlock()
	stats8 := hub.getSceneWaitingStats()

	st8 := stats8["eight-realtime"]
	if st8 == nil || !st8.IsJoinable || st8.WaitingCount != 6 {
		t.Fatalf("expected eight-realtime with 6/8 players to be joinable, got %+v", st8)
	}
}

func TestYansanUnbeatableTier1AndMaxOppCards(t *testing.T) {
	str3D := []Card{
		makeTestCard("3-♦", 3, "♦"),
		makeTestCard("4-♣", 4, "♣"),
		makeTestCard("5-♥", 5, "♥"),
		makeTestCard("6-♠", 6, "♠"),
		makeTestCard("7-♦", 7, "♦"),
	}
	combo3D := recognizeYansanCombo(str3D)
	if combo3D == nil || combo3D.Rank != 3 || combo3D.ComboTier != 1 {
		t.Fatalf("expected 3-4-5-6-7 straight with Rank=3, got %+v", combo3D)
	}
	// When maxOppCards is 4, a 5-card straight cannot be beaten
	if !isYansanUnbeatableCombo(combo3D, nil, nil, 4) {
		t.Fatalf("expected 5-card combo to be unbeatable when maxOppCards=4")
	}
	// When maxOppCards >= 5 and stronger 3-suit straight still exists unseen, must be false
	if isYansanUnbeatableCombo(combo3D, nil, nil, 5) {
		t.Fatalf("expected 3♦ straight not to be unbeatable while ♠3-4-5-6-7 is unseen and maxOppCards=5")
	}
}

func TestShisanshuiThreeFlushesAndStraightsNonFoul(t *testing.T) {
	cards := []Card{
		makeTestCard("sA", 14, "♠"), makeTestCard("sK", 13, "♠"), makeTestCard("sQ", 12, "♠"),
		makeTestCard("s10", 10, "♠"), makeTestCard("s9", 9, "♠"), makeTestCard("s7", 7, "♠"),
		makeTestCard("s5", 5, "♠"), makeTestCard("s2", 2, "♠"),
		makeTestCard("hJ", 11, "♥"), makeTestCard("h9", 9, "♥"), makeTestCard("h6", 6, "♥"),
		makeTestCard("h4", 4, "♥"), makeTestCard("h3", 3, "♥"),
	}
	for i := range cards {
		if cards[i].Suit == "♠" {
			cards[i].SuitVal = 4
		} else {
			cards[i].SuitVal = 3
		}
	}
	ok, lay := checkThreeFlushesLayout(cards)
	if !ok || lay == nil {
		t.Fatalf("expected valid 8+5 three_flushes layout")
	}
	if isFoulHand(lay.Head, lay.Mid, lay.Tail) {
		t.Fatalf("expected non-foul three_flushes layout, got foul")
	}
}

func TestMahjongMaTilesOverrideBackfill(t *testing.T) {
	stdWin := []MahjongTile{
		{ID: "wan-1-a", Type: "wan", Value: 1, Text: "一万"},
		{ID: "wan-2-a", Type: "wan", Value: 2, Text: "二万"},
		{ID: "wan-3-a", Type: "wan", Value: 3, Text: "三万"},
		{ID: "tiao-4-a", Type: "tiao", Value: 4, Text: "四条"},
		{ID: "tiao-5-a", Type: "tiao", Value: 5, Text: "五条"},
		{ID: "tiao-6-a", Type: "tiao", Value: 6, Text: "六条"},
		{ID: "tong-7-a", Type: "tong", Value: 7, Text: "七筒"},
		{ID: "tong-8-a", Type: "tong", Value: 8, Text: "八筒"},
		{ID: "tong-9-a", Type: "tong", Value: 9, Text: "九筒"},
		{ID: "wan-5-a", Type: "wan", Value: 5, Text: "五万"},
		{ID: "wan-5-b", Type: "wan", Value: 5, Text: "五万"},
		{ID: "wan-5-c", Type: "wan", Value: 5, Text: "五万"},
		{ID: "tong-2-a", Type: "tong", Value: 2, Text: "二筒"},
		{ID: "tong-2-b", Type: "tong", Value: 2, Text: "二筒"},
	}
	shortOverride := make([]MahjongTile, 6)
	for i := 0; i < 6; i++ {
		shortOverride[i] = MahjongTile{ID: fmt.Sprintf("ov-%d", i), Type: "tiao", Value: 1, Text: "一条"}
	}
	wall := []MahjongTile{
		{ID: "ov-0", Type: "tiao", Value: 1, Text: "一条"},
		{ID: "bw-1", Type: "wan", Value: 5, Text: "五万"},
		{ID: "bw-2", Type: "wan", Value: 2, Text: "二万"},
	}
	stl := computeMahjongSettlement(0, stdWin, nil, wall, "hongzhong-6", [4]int{}, nil, shortOverride)
	if stl.MaCount != 8 || len(stl.MaTiles) != 8 {
		t.Fatalf("expected 8 backfilled Ma tiles, got MaCount=%d len=%d", stl.MaCount, len(stl.MaTiles))
	}
	if stl.HitMaCount != 7 {
		t.Fatalf("expected HitMaCount=7, got %d", stl.HitMaCount)
	}
}

func TestWaitingRoom20MinAutoDissolveAndDisconnectCleanup(t *testing.T) {
	sm := newIsolatedTestStorage(t)
	bm := newBookingManager(sm)
	hub := newHub(sm, bm)

	now := nowMs()

	// 1. Disconnected player in custom waiting room frees seat immediately on unregisterClient
	cCreator := &WSConn{id: "sock-custom-creator", sendCh: make(chan wsFrame, 32)}
	cJoiner := &WSConn{id: "sock-custom-joiner", sendCh: make(chan wsFrame, 32)}
	hub.clientsMu.Lock()
	hub.clients[cCreator.id] = cCreator
	hub.clients[cJoiner.id] = cJoiner
	hub.presence[cCreator.id] = &ClientPresenceInfo{SocketID: cCreator.id, GameType: "lobby", LastSeen: now}
	hub.presence[cJoiner.id] = &ClientPresenceInfo{SocketID: cJoiner.id, GameType: "lobby", LastSeen: now}
	hub.clientsMu.Unlock()

	hub.handleRoomCreate(cCreator, map[string]interface{}{
		"gameType":   "yansan",
		"playerId":   "u-custom-1",
		"playerName": "房主甲",
		"title":      "二十测试房",
	})

	hub.roomMu.Lock()
	createdRoomID := cCreator.sceneRoomID
	createdRoom := hub.rooms[createdRoomID]
	hub.roomMu.Unlock()
	if createdRoomID == "" || createdRoom == nil {
		t.Fatalf("expected custom room created and bound to client.sceneRoomID")
	}

	hub.handleRoomJoin(cJoiner, map[string]interface{}{
		"roomId":     createdRoomID,
		"playerId":   "u-custom-2",
		"playerName": "牌友乙",
	})
	if cJoiner.sceneRoomID != createdRoomID {
		t.Fatalf("expected joiner client.sceneRoomID=%s, got %s", createdRoomID, cJoiner.sceneRoomID)
	}

	// Joiner disconnects while waiting -> seat must be freed cleanly
	hub.unregisterClient(cJoiner)
	hub.roomMu.Lock()
	remPlayers := len(hub.rooms[createdRoomID].Players)
	hub.roomMu.Unlock()
	if remPlayers != 1 {
		t.Fatalf("expected custom waiting room to drop disconnected joiner and retain 1 player, got %d", remPlayers)
	}

	// 2. Custom room exceeding 20 minutes without starting auto-dissolves and notifies creator
	hub.roomMu.Lock()
	hub.rooms[createdRoomID].WaitingSince = now - waitingRoomTimeoutMs - 1000
	hub.roomMu.Unlock()
	hub.tickRooms()

	hub.roomMu.Lock()
	stillExists := hub.rooms[createdRoomID] != nil
	hub.roomMu.Unlock()
	if stillExists {
		t.Fatalf("expected custom waiting room %s to auto-dissolve after 20 minutes", createdRoomID)
	}
	if cCreator.sceneRoomID != "" {
		t.Fatalf("expected creator sceneRoomID cleared after room dissolution, got %q", cCreator.sceneRoomID)
	}
	foundDissolved := false
	for {
		select {
		case f := <-cCreator.sendCh:
			var m map[string]interface{}
			if json.Unmarshal(f.data, &m) == nil && m["type"] == "room_dissolved" && m["reason"] == "waiting_timeout" {
				foundDissolved = true
			}
		default:
			goto doneDrainCreator
		}
	}
doneDrainCreator:
	if !foundDissolved {
		t.Fatalf("expected room_dissolved waiting_timeout message sent to connected creator")
	}

	// 3. Dead-socket ghost occupant in scene waiting room is pruned on tickRooms
	cAlive := &WSConn{id: "sock-scene-alive", sendCh: make(chan wsFrame, 32)}
	hub.clientsMu.Lock()
	hub.clients[cAlive.id] = cAlive
	hub.presence[cAlive.id] = &ClientPresenceInfo{SocketID: cAlive.id, GameType: "mahjong", SceneMode: "standard-6", LastSeen: now}
	hub.clientsMu.Unlock()

	sceneRoomID := "SCENE-mahjong-ghost"
	hub.roomMu.Lock()
	cAlive.sceneRoomID = sceneRoomID
	cAlive.scenePlayerID = "u-alive"
	hub.sceneRooms[sceneRoomID] = &SceneWaitingRoom{
		ID:           sceneRoomID,
		GameType:     "mahjong",
		SceneMode:    "standard-6",
		MaxPlayers:   4,
		Status:       "waiting",
		CreatedAt:    now - 60000,
		WaitingSince: now - 60000,
		Players: []ScenePlayer{
			{ID: "u-alive", Name: "在线玩家", Seat: 0, SocketID: cAlive.id},
			{ID: "u-ghost", Name: "掉线占座", Seat: 1, SocketID: "sock-dead-missing"},
		},
	}
	hub.roomMu.Unlock()

	hub.tickRooms()

	hub.roomMu.Lock()
	srAfterPrune := hub.sceneRooms[sceneRoomID]
	hub.roomMu.Unlock()
	if srAfterPrune == nil || len(srAfterPrune.Players) != 1 || srAfterPrune.Players[0].ID != "u-alive" {
		t.Fatalf("expected dead-socket ghost occupant to be pruned, got %+v", srAfterPrune)
	}

	// 4. Scene waiting room exceeding 20 minutes dissolves and resets presence to lobby
	hub.roomMu.Lock()
	hub.sceneRooms[sceneRoomID].WaitingSince = now - waitingRoomTimeoutMs - 5000
	hub.roomMu.Unlock()
	hub.tickRooms()

	hub.roomMu.Lock()
	srGone := hub.sceneRooms[sceneRoomID] == nil
	rm202Preserved := hub.rooms["RM-202"] != nil
	hub.roomMu.Unlock()
	if !srGone {
		t.Fatalf("expected scene waiting room %s to auto-dissolve after 20 minutes", sceneRoomID)
	}
	if !rm202Preserved {
		t.Fatalf("expected showcase room RM-202 to remain preserved")
	}
}

func TestStaticServingSecurityAndCache(t *testing.T) {
	tmp := withTempWorkspace(t)
	if err := os.MkdirAll(filepath.Join(tmp, "dist", "assets"), 0755); err != nil {
		t.Fatalf("mkdir dist: %v", err)
	}
	if err := os.WriteFile(filepath.Join(tmp, "dist", "index.html"), []byte(`<!doctype html><html><body><div id="app"></div><script src="/assets/index-Test123.js"></script></body></html>`), 0644); err != nil {
		t.Fatalf("write index.html: %v", err)
	}
	if err := os.WriteFile(filepath.Join(tmp, "dist", ".frontend-hash"), []byte("deadbeef1234"), 0644); err != nil {
		t.Fatalf("write .frontend-hash: %v", err)
	}
	if err := os.WriteFile(filepath.Join(tmp, "dist", "manifest.json"), []byte(`{"name":"test"}`), 0644); err != nil {
		t.Fatalf("write manifest.json: %v", err)
	}
	if err := os.WriteFile(filepath.Join(tmp, "dist", "app-config.json"), []byte(`{"serverUrl":"https://example.com"}`), 0644); err != nil {
		t.Fatalf("write app-config.json: %v", err)
	}

	sm := newStorageManager()
	t.Cleanup(func() { _ = sm.FlushSync() })
	bm := newBookingManager(sm)
	hub := newHub(sm, bm)
	tm := newTelegramManager()
	handler := setupRoutes(hub, tm)

	// 1. Dotfiles inside dist/ must be blocked with 404
	dotReq := httptest.NewRequest(http.MethodGet, "/.frontend-hash", nil)
	dotRec := httptest.NewRecorder()
	handler.ServeHTTP(dotRec, dotReq)
	if dotRec.Code != http.StatusNotFound {
		t.Fatalf("expected 404 on /.frontend-hash, got %d", dotRec.Code)
	}

	// 2. manifest.json and app-config.json must serve 200 no-store even with If-Modified-Since
	for _, path := range []string{"/manifest.json", "/app-config.json"} {
		req := httptest.NewRequest(http.MethodGet, path, nil)
		req.Header.Set("If-Modified-Since", "Wed, 21 Oct 2015 07:28:00 GMT")
		rec := httptest.NewRecorder()
		handler.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 on %s even with If-Modified-Since, got %d", path, rec.Code)
		}
		if cc := rec.Header().Get("Cache-Control"); !strings.Contains(cc, "no-store") {
			t.Fatalf("expected no-store Cache-Control on %s, got %q", path, cc)
		}
		if cf := rec.Header().Get("Cloudflare-CDN-Cache-Control"); cf != "no-store" {
			t.Fatalf("expected Cloudflare-CDN-Cache-Control=no-store on %s, got %q", path, cf)
		}
	}

	// 3. /api/health reports activeBundle and frontendHash
	hReq := httptest.NewRequest(http.MethodGet, "/api/health", nil)
	hRec := httptest.NewRecorder()
	handler.ServeHTTP(hRec, hReq)
	var health map[string]interface{}
	if err := json.Unmarshal(hRec.Body.Bytes(), &health); err != nil {
		t.Fatalf("decode health: %v", err)
	}
	if health["activeBundle"] != "index-Test123.js" {
		t.Fatalf("expected activeBundle=index-Test123.js, got %v", health["activeBundle"])
	}
	if health["frontendHash"] != "deadbeef1234" {
		t.Fatalf("expected frontendHash=deadbeef1234, got %v", health["frontendHash"])
	}
}

func TestMahjongMultiplayerLifecycleAndLianzhuang(t *testing.T) {
	withTempWorkspace(t)
	sm := newStorageManager()
	t.Cleanup(func() { _ = sm.FlushSync() })
	bm := newBookingManager(sm)
	hub := newHub(sm, bm)

	// 1. Seed 4 human user profiles and connect 4 sockets
	conns := make([]*WSConn, 4)
	for i := 0; i < 4; i++ {
		uid := fmt.Sprintf("u-mj-%d", i)
		sm.WithDBWrite(func(db *DatabaseSchema) bool {
			db.Profiles[uid] = &UserProfile{
				ID:     uid,
				Name:   fmt.Sprintf("牌友%d", i),
				Avatar: "🀄",
				Coins:  5000,
				Rating: 1900,
				Level:  3,
			}
			return true
		})
		c := &WSConn{id: fmt.Sprintf("sock-mj-%d", i), authenticatedUserID: uid, sendCh: make(chan wsFrame, 64)}
		conns[i] = c
		hub.clientsMu.Lock()
		hub.clients[c.id] = c
		hub.clientsMu.Unlock()
	}

	for i := 0; i < 4; i++ {
		hub.handleSceneJoin(conns[i], map[string]interface{}{
			"gameType":   "mahjong",
			"sceneMode":  "hongzhong-6",
			"maxPlayers": 4,
			"playerId":   fmt.Sprintf("u-mj-%d", i),
			"playerName": fmt.Sprintf("牌友%d", i),
			"avatar":     "🀄",
		})
	}

	roomID := conns[0].sceneRoomID
	if roomID == "" {
		t.Fatalf("expected 4 players to be matched into a Mahjong room")
	}

	hub.roomMu.Lock()
	room := hub.rooms[roomID]
	sr := hub.sceneRooms[roomID]
	if room == nil || sr == nil || room.Deal == nil {
		hub.roomMu.Unlock()
		t.Fatalf("expected authoritative room and deal to be created")
	}
	room.Status = "playing"
	sr.Status = "playing"
	room.BoardState.Phase = "playing"
	dealer := room.Deal.DealerSeat
	if dealer < 0 || dealer >= 4 {
		hub.roomMu.Unlock()
		t.Fatalf("invalid dealer seat %d", dealer)
	}
	if len(room.Deal.MahjongSeatCards[dealer]) != 14 {
		hub.roomMu.Unlock()
		t.Fatalf("expected dealer seat %d to have 14 tiles, got %d", dealer, len(room.Deal.MahjongSeatCards[dealer]))
	}
	if len(room.Deal.RemainingWall) != 83 {
		hub.roomMu.Unlock()
		t.Fatalf("expected 83 remaining wall tiles, got %d", len(room.Deal.RemainingWall))
	}

	// Verify sanitizeDealForSeat hides opponents' tiles
	sDealMap := sanitizeDealForSeat(room.Deal, 0)
	rawSeatCards := sDealMap["seatCards"].(map[int][]MahjongTile)
	oppSeat := (dealer + 1) % 4
	if oppSeat == 0 {
		oppSeat = 1
	}
	for _, tile := range rawSeatCards[oppSeat] {
		if !tile.Hidden {
			hub.roomMu.Unlock()
			t.Fatalf("expected opponent tile in seat %d to be masked for seat 0", oppSeat)
		}
	}

	// 2. Setup deterministic Peng -> Kong -> Hu flow for seat 2 (non-dealer or dealer)
	claimSeat := (dealer + 2) % 4
	discTile := MahjongTile{ID: "wan-3-0", Type: "wan", Value: 3, Text: "三万", Color: "#DC2626"}
	room.Deal.MahjongSeatCards[dealer][0] = discTile
	room.Deal.MahjongSeatCards[claimSeat] = []MahjongTile{
		{ID: "wan-3-1", Type: "wan", Value: 3, Text: "三万"},
		{ID: "wan-3-2", Type: "wan", Value: 3, Text: "三万"},
		{ID: "tiao-2-0", Type: "tiao", Value: 2, Text: "二条"},
		{ID: "tiao-3-0", Type: "tiao", Value: 3, Text: "三条"},
		{ID: "tiao-4-0", Type: "tiao", Value: 4, Text: "四条"},
		{ID: "tong-5-0", Type: "tong", Value: 5, Text: "五筒"},
		{ID: "tong-6-0", Type: "tong", Value: 6, Text: "六筒"},
		{ID: "tong-7-0", Type: "tong", Value: 7, Text: "七筒"},
		{ID: "wan-8-0", Type: "wan", Value: 8, Text: "八万"},
		{ID: "wan-8-1", Type: "wan", Value: 8, Text: "八万"},
		{ID: "wan-9-0", Type: "wan", Value: 9, Text: "九万"},
		{ID: "wan-9-1", Type: "wan", Value: 9, Text: "九万"},
		{ID: "wan-9-2", Type: "wan", Value: 9, Text: "九万"},
	}

	// Dealer discards 三万 -> opens ClaimWindow including claimSeat
	handleMahjongGameMove(hub.ctx, conns[dealer], room, dealer, "discard", map[string]interface{}{
		"action": "discard",
		"seat":   dealer,
		"tile":   discTile,
	})
	if room.BoardState.ExtraState.ClaimWindow == nil {
		hub.roomMu.Unlock()
		t.Fatalf("expected ClaimWindow to open when claimSeat holds 2 copies of discarded tile")
	}

	// ClaimSeat performs Peng
	handleMahjongGameMove(hub.ctx, conns[claimSeat], room, claimSeat, "peng", map[string]interface{}{
		"action":          "peng",
		"seat":            claimSeat,
		"tile":            discTile,
		"targetDiscardId": discTile.ID,
	})
	if room.TurnSeat != claimSeat || len(room.BoardState.ExtraState.MahjongMelds[claimSeat]) != 1 {
		hub.roomMu.Unlock()
		t.Fatalf("expected claimSeat %d to hold turn and 1 meld after peng", claimSeat)
	}

	// Give claimSeat 4x 九万 (7 + 4 = 11 tiles, 3k+2) and verify An-Gang broadcasts kongHistory and updates SeatKongScores
	room.Deal.MahjongSeatCards[claimSeat] = append(room.Deal.MahjongSeatCards[claimSeat][:7],
		MahjongTile{ID: "wan-9-0", Type: "wan", Value: 9, Text: "九万"},
		MahjongTile{ID: "wan-9-1", Type: "wan", Value: 9, Text: "九万"},
		MahjongTile{ID: "wan-9-2", Type: "wan", Value: 9, Text: "九万"},
		MahjongTile{ID: "wan-9-3", Type: "wan", Value: 9, Text: "九万"},
	)
	room.Deal.RemainingWall = append(room.Deal.RemainingWall, MahjongTile{ID: "zi-5-0", Type: "zi", Value: 5, Text: "红中", IsRedDragon: true})
	// Drain buffered messages before gang
	for _, c := range conns {
	drainBeforeGang:
		for {
			select {
			case <-c.sendCh:
			default:
				break drainBeforeGang
			}
		}
	}

	handleMahjongGameMove(hub.ctx, conns[claimSeat], room, claimSeat, "gang", map[string]interface{}{
		"action":   "gang",
		"seat":     claimSeat,
		"gangType": "an",
		"tile":     MahjongTile{ID: "wan-9-0", Type: "wan", Value: 9, Text: "九万"},
	})
	if room.BoardState.SeatKongScores[claimSeat] != 30 || len(room.BoardState.ExtraState.KongHistory) != 1 {
		hub.roomMu.Unlock()
		t.Fatalf("expected An-Gang to add +30 score and record kongHistory, got %v / %d", room.BoardState.SeatKongScores, len(room.BoardState.ExtraState.KongHistory))
	}
	foundKongHistoryBroadcast := false
drainGang:
	for {
		select {
		case f := <-conns[dealer].sendCh:
			var m map[string]interface{}
			if json.Unmarshal(f.data, &m) == nil && m["type"] == "game_event" {
				if ev, ok := m["event"].(map[string]interface{}); ok && ev["action"] == "gang" {
					if kh, ok := ev["kongHistory"].([]interface{}); ok && len(kh) == 1 {
						foundKongHistoryBroadcast = true
					}
				}
			}
		default:
			break drainGang
		}
	}
	if !foundKongHistoryBroadcast {
		hub.roomMu.Unlock()
		t.Fatalf("expected gang game_event broadcast to include kongHistory")
	}

	// Setup winning hand (2 melds + 8 tiles forming 2 melds + 1 pair) for claimSeat and trigger Hu
	room.Deal.MahjongSeatCards[claimSeat] = []MahjongTile{
		{ID: "tiao-2-0", Type: "tiao", Value: 2, Text: "二条"},
		{ID: "tiao-3-0", Type: "tiao", Value: 3, Text: "三条"},
		{ID: "tiao-4-0", Type: "tiao", Value: 4, Text: "四条"},
		{ID: "tong-5-0", Type: "tong", Value: 5, Text: "五筒"},
		{ID: "tong-6-0", Type: "tong", Value: 6, Text: "六筒"},
		{ID: "tong-7-0", Type: "tong", Value: 7, Text: "七筒"},
		{ID: "wan-8-0", Type: "wan", Value: 8, Text: "八万"},
		{ID: "wan-8-1", Type: "wan", Value: 8, Text: "八万"},
	}
	handleMahjongGameMove(hub.ctx, conns[claimSeat], room, claimSeat, "hu", map[string]interface{}{
		"action": "hu",
		"seat":   claimSeat,
	})
	if room.BoardState.Phase != "ended" || sr.LastWinnerSeat == nil || *sr.LastWinnerSeat != claimSeat {
		hub.roomMu.Unlock()
		t.Fatalf("expected phase ended and LastWinnerSeat=%d, got phase=%s lastWinner=%v", claimSeat, room.BoardState.Phase, sr.LastWinnerSeat)
	}
	hub.roomMu.Unlock()

	// Verify DB coin settlement stays strictly zero-sum across all 4 players
	totalCoins := 0
	sm.WithDBRead(func(db *DatabaseSchema) {
		for i := 0; i < 4; i++ {
			uid := fmt.Sprintf("u-mj-%d", i)
			if p := db.Profiles[uid]; p != nil {
				totalCoins += p.Coins
			}
		}
	})
	if totalCoins != 20000 {
		t.Fatalf("expected zero-sum coin settlement totaling 20000, got %d", totalCoins)
	}

	// 3. All 4 players click ready -> round 2 starts with 连庄 (DealerSeat == claimSeat)
	for i := 0; i < 4; i++ {
		hub.handleScenePlayerReady(conns[i], map[string]interface{}{
			"roomId":     roomID,
			"playerId":   fmt.Sprintf("u-mj-%d", i),
			"isReady":    true,
		}, "scene_player_ready")
	}

	hub.roomMu.Lock()
	defer hub.roomMu.Unlock()
	if room.RoundIndex != 2 || room.Deal == nil || room.Deal.DealerSeat != claimSeat || room.TurnSeat != claimSeat {
		t.Fatalf("expected round 2 consecutive dealer (连庄) seat %d, got round=%d dealer=%d turn=%d",
			claimSeat, room.RoundIndex, room.Deal.DealerSeat, room.TurnSeat)
	}
}

func TestMahjongDrawStalemateVoidsAllKongs(t *testing.T) {
	withTempWorkspace(t)
	sm := newStorageManager()
	t.Cleanup(func() { _ = sm.FlushSync() })
	bm := newBookingManager(sm)
	hub := newHub(sm, bm)

	conns := make([]*WSConn, 4)
	for i := 0; i < 4; i++ {
		uid := fmt.Sprintf("u-stale-%d", i)
		sm.WithDBWrite(func(db *DatabaseSchema) bool {
			db.Profiles[uid] = &UserProfile{
				ID:     uid,
				Name:   fmt.Sprintf("流局茶客%d", i),
				Avatar: "🀄",
				Coins:  5000,
				Rating: 1900,
				Level:  3,
			}
			return true
		})
		c := &WSConn{id: fmt.Sprintf("sock-stale-%d", i), authenticatedUserID: uid, sendCh: make(chan wsFrame, 64)}
		conns[i] = c
		hub.clientsMu.Lock()
		hub.clients[c.id] = c
		hub.clientsMu.Unlock()
	}

	for i := 0; i < 4; i++ {
		hub.handleSceneJoin(conns[i], map[string]interface{}{
			"gameType":   "mahjong",
			"sceneMode":  "hongzhong-6",
			"maxPlayers": 4,
			"playerId":   fmt.Sprintf("u-stale-%d", i),
			"playerName": fmt.Sprintf("流局茶客%d", i),
			"avatar":     "🀄",
		})
	}

	roomID := conns[0].sceneRoomID
	hub.roomMu.Lock()
	room := hub.rooms[roomID]
	sr := hub.sceneRooms[roomID]
	room.Status = "playing"
	sr.Status = "playing"
	room.BoardState.Phase = "playing"

	// Simulate prior An-Kong (+30 / -10 each) and Ming-Kong (+10 / -10) accumulated before stalemate
	room.BoardState.SeatKongScores = []int{40, -20, -10, -10}
	room.BoardState.ExtraState.KongHistory = []MahjongKongRecord{
		{GangType: "an", Seat: 0, Tile: MahjongTile{ID: "wan-9-0", Type: "wan", Value: 9, Text: "九万"}, Deltas: [4]int{30, -10, -10, -10}},
		{GangType: "ming", Seat: 0, Tile: MahjongTile{ID: "tiao-2-0", Type: "tiao", Value: 2, Text: "二条"}, Deltas: [4]int{10, -10, 0, 0}},
	}
	room.Deal.RemainingWall = nil
	room.BoardState.ExtraState.WallRemaining = 0

	executeMahjongDrawStalemate(hub.ctx, room, 0, "")

	for i, sc := range room.BoardState.SeatKongScores {
		if sc != 0 {
			hub.roomMu.Unlock()
			t.Fatalf("expected SeatKongScores[%d] voided to 0 on stalemate, got %d", i, sc)
		}
	}
	if len(room.BoardState.ExtraState.KongHistory) != 0 {
		hub.roomMu.Unlock()
		t.Fatalf("expected KongHistory cleared on stalemate, got %d", len(room.BoardState.ExtraState.KongHistory))
	}
	if sr.LastWinnerSeat != nil || room.LastWinnerSeat != nil {
		hub.roomMu.Unlock()
		t.Fatalf("expected LastWinnerSeat cleared on stalemate")
	}
	hub.roomMu.Unlock()

	// Verify NO player lost or won any coins in DB
	sm.WithDBRead(func(db *DatabaseSchema) {
		for i := 0; i < 4; i++ {
			uid := fmt.Sprintf("u-stale-%d", i)
			if db.Profiles[uid].Coins != 5000 {
				t.Fatalf("expected player %s coins unchanged at 5000 on stalemate, got %d", uid, db.Profiles[uid].Coins)
			}
		}
	})
}

func TestSceneLeaveClearsPresenceAndStats(t *testing.T) {
	withTempWorkspace(t)
	sm := newStorageManager()
	t.Cleanup(func() { _ = sm.FlushSync() })
	bm := newBookingManager(sm)
	hub := newHub(sm, bm)

	uid := "u-leave-1"
	c := &WSConn{id: "sock-leave-1", authenticatedUserID: uid, sendCh: make(chan wsFrame, 64)}
	hub.clientsMu.Lock()
	hub.clients[c.id] = c
	hub.presence[c.id] = &ClientPresenceInfo{
		SocketID:   c.id,
		PlayerID:   uid,
		PlayerName: "离座茶客",
		GameType:   "mahjong",
		SceneMode:  "hongzhong-6",
		LastSeen:   nowMs(),
	}
	hub.clientsMu.Unlock()

	hub.handleSceneJoin(c, map[string]interface{}{
		"gameType":   "mahjong",
		"sceneMode":  "hongzhong-6",
		"maxPlayers": 4,
		"player": map[string]interface{}{
			"id":     uid,
			"name":   "离座茶客",
			"avatar": "🀄",
			"coins":  5000,
		},
	})

	if c.sceneRoomID == "" {
		t.Fatalf("expected c.sceneRoomID populated after scene_join")
	}
	statsBefore := hub.getSceneWaitingStats()
	stBefore := statsBefore["hongzhong-6"]
	if stBefore == nil || stBefore.WaitingCount != 1 || stBefore.TotalInScene != 1 {
		t.Fatalf("expected hongzhong-6 waiting/total == 1 before scene_leave, got %+v", stBefore)
	}

	// Send scene_leave with empty/mismatched roomId (simulates chatroom exit-seat edge case)
	hub.handleSceneLeave(c, map[string]interface{}{
		"roomId":     "",
		"gameType":   "mahjong",
		"sceneMode":  "hongzhong-6",
		"playerId":   uid,
		"playerName": "离座茶客",
	})

	if c.sceneRoomID != "" || c.scenePlayerID != "" {
		t.Fatalf("expected c.sceneRoomID & c.scenePlayerID cleared after scene_leave, got room=%q player=%q", c.sceneRoomID, c.scenePlayerID)
	}

	hub.clientsMu.RLock()
	pr := hub.presence[c.id]
	hub.clientsMu.RUnlock()
	if pr == nil || pr.GameType != "lobby" || pr.SceneMode != "" {
		t.Fatalf("expected presence reset to lobby with empty SceneMode, got %+v", pr)
	}

	statsAfter := hub.getSceneWaitingStats()
	if len(statsAfter) != 0 {
		t.Fatalf("expected empty sceneWaitingStats after sole player left, got %+v", statsAfter)
	}

	counts := hub.getRealGamePresence()
	if counts.Mahjong != 0 {
		t.Fatalf("expected RealPresenceCounts.Mahjong == 0 after scene_leave, got %d", counts.Mahjong)
	}

	raw, err := json.Marshal(counts)
	if err != nil {
		t.Fatalf("marshal RealPresenceCounts: %v", err)
	}
	if !strings.Contains(string(raw), `"sceneWaitingStats":{}`) {
		t.Fatalf("expected JSON to explicitly contain \"sceneWaitingStats\":{} (not omitted), got %s", string(raw))
	}
}

