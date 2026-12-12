// A second call participant for the integration tests: a gomuks client that
// joins calls and exchanges their encryption keys, reporting what happens as
// JSON lines on stdout and taking commands as JSON lines on stdin. Media is
// left to the tests, which connect to LiveKit with what this reports.
package main

import (
	"bufio"
	"context"
	"encoding/json"
	"flag"
	"os"
	"path/filepath"
	"sync"
	"time"

	_ "github.com/mattn/go-sqlite3"
	"github.com/rs/zerolog"
	"go.mau.fi/util/dbutil"
	"maunium.net/go/mautrix/event"
	"maunium.net/go/mautrix/id"

	"go.mau.fi/gomuks/pkg/hicli"
	"go.mau.fi/gomuks/pkg/hicli/jsoncmd"
)

var output sync.Mutex

func report(fields map[string]any) {
	output.Lock()
	defer output.Unlock()
	_ = json.NewEncoder(os.Stdout).Encode(fields)
}

func fail(err error) {
	report(map[string]any{"event": "error", "error": err.Error()})
	os.Exit(1)
}

func main() {
	homeserver := flag.String("homeserver", "", "Homeserver URL")
	user := flag.String("user", "", "Username")
	password := flag.String("password", "", "Password")
	data := flag.String("data", "", "Directory for the client's database")
	recoveryFile := flag.String("recovery", "", "File the account's recovery key is kept in")
	flag.Parse()

	log := zerolog.New(zerolog.ConsoleWriter{Out: os.Stderr}).With().Timestamp().Logger()
	ctx := log.WithContext(context.Background())
	db, err := dbutil.NewWithDialect(filepath.Join(*data, "gomuks.db"), "sqlite3-fk-wal")
	if err != nil {
		fail(err)
	}

	cli := hicli.New(db, nil, log, []byte("nexus-e2e"), func(evt any) {
		if key, ok := evt.(*jsoncmd.RTCKey); ok {
			report(map[string]any{
				"event":    "key",
				"room_id":  key.RoomID,
				"identity": key.Identity,
				"index":    key.Index,
				"key":      key.Key,
				"use":      key.Use,
			})
		}
	})
	cli.InitialDeviceDisplayName = "Nexus e2e peer"
	if err = cli.Load(ctx, ""); err != nil {
		fail(err)
	} else if err = cli.Start(ctx); err != nil {
		fail(err)
	} else if err = cli.LoginPassword(ctx, *homeserver, *user, *password); err != nil {
		fail(err)
	}
	// Cross-signed, as others only take call keys from cross-signed devices.
	// Later devices verify with the first's recovery key, as resetting the
	// cross-signing keys would make others distrust them.
	if recoveryKey, err := os.ReadFile(*recoveryFile); err == nil {
		err = cli.Verify(ctx, string(recoveryKey))
		if err != nil {
			fail(err)
		}
	} else {
		recovery, err := cli.API.GenerateRecoveryKey(&jsoncmd.GenerateRecoveryKeyParams{})
		if err != nil {
			fail(err)
		}
		err = cli.API.ResetEncryption(ctx, &jsoncmd.ResetEncryptionParams{
			RecoveryKeyResponse: *recovery,
			AccountPassword:     *password,
		})
		if err != nil {
			fail(err)
		} else if err = os.WriteFile(*recoveryFile, []byte(recovery.RecoveryKey), 0o600); err != nil {
			fail(err)
		}
	}
	report(map[string]any{"event": "ready", "user_id": cli.Account.UserID, "device_id": cli.Account.DeviceID})

	commands := bufio.NewScanner(os.Stdin)
	for commands.Scan() {
		var cmd struct {
			Command  string    `json:"command"`
			RoomID   id.RoomID `json:"room_id"`
			MemberID string    `json:"member_id"`
		}
		if err = json.Unmarshal(commands.Bytes(), &cmd); err != nil {
			fail(err)
		}
		switch cmd.Command {
		case "join":
			// The room may not have come down sync yet
			var joined *jsoncmd.RTCJoinResponse
			for range 60 {
				if joined, err = cli.JoinRTC(ctx, cmd.RoomID, false); err == nil {
					break
				}
				time.Sleep(500 * time.Millisecond)
			}
			if err != nil {
				fail(err)
			}
			report(map[string]any{
				"event":     "joined",
				"member_id": joined.MemberID,
				"identity":  event.LivekitParticipantIdentity(cli.Account.UserID, joined.MemberID),
				"url":       joined.URL,
				"token":     joined.Token,
				"encrypted": joined.Encrypted,
			})
		case "leave":
			cli.LeaveRTC(ctx, cmd.MemberID)
			report(map[string]any{"event": "left"})
		}
	}
	cli.Stop()
}
