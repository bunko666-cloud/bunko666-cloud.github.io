-- Book 21: 雙翼落地的清單 (Dual-Raptor + Fox-Bat Zero-Trust XMPP Stack)
-- Live PostgreSQL 19.0 Reproducible Verification Suite
-- Extensions: hufu 0.1.0 (#20), daguanjiu 0.1.0 (#21), heichiyuan 0.1.0 (#22)
\set ON_ERROR_STOP on
\timing on

CREATE EXTENSION IF NOT EXISTS hufu;
CREATE EXTENSION IF NOT EXISTS daguanjiu;
CREATE EXTENSION IF NOT EXISTS heichiyuan;

-- 1. Version & pg_proc PARALLEL SAFE audit across all 3 extensions
SELECT
    hfu_version() AS hufu_ver,
    dgj_version() AS daguanjiu_ver,
    hcy_version() AS heichiyuan_ver;

SELECT
    CASE
        WHEN proname LIKE 'hfu_%' THEN 'hufu (#20)'
        WHEN proname LIKE 'dgj_%' THEN 'daguanjiu (#21)'
        WHEN proname LIKE 'hcy_%' THEN 'heichiyuan (#22)'
    END AS extension_name,
    count(*) AS total_funcs,
    count(*) FILTER (WHERE proparallel = 's') AS parallel_safe,
    count(*) FILTER (WHERE provolatile = 'i') AS immutable_cnt,
    count(*) FILTER (WHERE provolatile = 'v') AS volatile_cnt
FROM pg_proc
WHERE proname LIKE 'hfu_%' OR proname LIKE 'dgj_%' OR proname LIKE 'hcy_%'
GROUP BY 1
ORDER BY 1;

-- 2. End-to-End Three-Tier SOP Verification (Small E-Commerce -> Large E-Commerce -> Multinational)
DROP TABLE IF EXISTS book21_sealed_archive;
CREATE TEMP TABLE book21_sealed_archive (
    id          serial PRIMARY KEY,
    tier        text NOT NULL,
    room_id     text NOT NULL,
    sealed_blob text NOT NULL
);

DO $$
DECLARE
    v_now          bigint := 1798000000;
    -- Tier 1: Shanlan x Tiangeng
    v_t1_ca        jsonb;
    v_xiaolan      jsonb;
    v_heqing       jsonb;
    v_xiaokai      jsonb;
    v_xiaolan_cert jsonb;
    v_heqing_cert  jsonb;
    v_xiaokai_cert jsonb;
    v_t1_crl_v2    jsonb;
    v_xk_check     jsonb;
    v_grp_e1       jsonb;
    v_xk_grp_e1    jsonb;
    v_gmsg1        jsonb;
    v_gdec1        jsonb;
    v_grp_e2       jsonb;
    v_gmsg2        jsonb;
    v_xk_blocked   boolean := false;

    -- Tier 1: Out-of-order PQ Hybrid Double Ratchet + 128-bit Replay Window
    v_hq_pk        jsonb;
    v_init         jsonb;
    v_acc          jsonb;
    v_xl_st        jsonb;
    v_hq_st        jsonb;
    v_f0           jsonb;
    v_f1           jsonb;
    v_f2           jsonb;
    v_d2           jsonb;
    v_d0           jsonb;
    v_d1           jsonb;
    v_replay_hit   boolean := false;
    v_rw           jsonb;
    v_rw_dup       jsonb;

    -- Tier 2: Island Mall Anti-Impersonation (12.8M) + 2-of-2 Multi-Sig (3.5M)
    v_t2_ca        jsonb;
    v_fake_ca      jsonb;
    v_ceo          jsonb;
    v_cfo          jsonb;
    v_scammer      jsonb;
    v_ceo_cert     jsonb;
    v_cfo_cert     jsonb;
    v_fake_cert    jsonb;
    v_fake_dir     jsonb;
    v_fake_ver     jsonb;
    v_prop         jsonb;
    v_sig_ceo      jsonb;
    v_sig_cfo      jsonb;
    v_prop_ver     jsonb;

    -- Tier 3: Seabreeze Multinational PQ Archive + BLAKE3 Chains
    v_archive_kp   jsonb;
    v_sealed_1     text;
    v_sealed_2     text;
    v_opened_1     text;
    v_tx0          text := repeat('0', 64);
    v_tx1          text;
    v_tx2          text;
    v_tx_ver       jsonb;
    v_au0          text := repeat('0', 64);
    v_au1          text;
    v_au2          text;
    v_au_ver       jsonb;
    v_plain_hits   integer;
BEGIN
    -- =========================================================================
    -- TIER 1: 山嵐焙豆所 x 田埂小農舖 (Onboarding, Offboarding CRL + Epoch Rotate)
    -- =========================================================================
    v_t1_ca   := dgj_ca_keygen('Shanlan-Tiangeng Alliance', 'ca-t1-2026');
    v_xiaolan := dgj_member_keygen('xiaolan@shanlan.tw', '林曉嵐', 'OWNER', 'Roastery', 'k-xl');
    v_heqing  := dgj_member_keygen('heqing@tiangeng.tw', '陳禾晴', 'OWNER', 'FarmShop', 'k-hq');
    v_xiaokai := dgj_member_keygen('xiaokai@shanlan.tw', '小凱', 'STAFF', 'Packing', 'k-xk');

    v_xiaolan_cert := dgj_issue_cert(v_t1_ca->>'sk', 'Shanlan-Tiangeng Alliance', 'xiaolan@shanlan.tw', '林曉嵐', 'OWNER', 'Roastery', v_xiaolan->>'pk', 5000000, v_now - 3600, v_now + 86400*180, 'ser-xl-001');
    v_heqing_cert  := dgj_issue_cert(v_t1_ca->>'sk', 'Shanlan-Tiangeng Alliance', 'heqing@tiangeng.tw', '陳禾晴', 'OWNER', 'FarmShop', v_heqing->>'pk', 5000000, v_now - 3600, v_now + 86400*180, 'ser-hq-001');
    v_xiaokai_cert := dgj_issue_cert(v_t1_ca->>'sk', 'Shanlan-Tiangeng Alliance', 'xiaokai@shanlan.tw', '小凱', 'STAFF', 'Packing', v_xiaokai->>'pk', 0, v_now - 3600, v_now + 86400*90, 'ser-xk-001');

    -- Part-timer offboards: CRL v2 revokes ser-xk-001
    v_t1_crl_v2 := dgj_revoke_list_sign(v_t1_ca->>'sk', 'Shanlan-Tiangeng Alliance', '["ser-xk-001"]'::jsonb, v_now, 2);
    v_xk_check  := dgj_verify_cert(v_xiaokai_cert, v_t1_ca->>'pk', v_now, v_t1_crl_v2);
    IF (v_xk_check->>'valid')::boolean OR (v_xk_check->>'reason') <> 'cert_revoked' THEN
        RAISE EXCEPTION 'Expected cert_revoked for offboarded staff, got %', v_xk_check;
    END IF;

    -- MUC Group Sender Keys: epoch 1 -> epoch 2 rotation blocks ex-staff
    v_grp_e1    := hcy_group_init('room:giftbox-2026', 'xiaolan@shanlan.tw', 1);
    v_xk_grp_e1 := v_grp_e1;
    v_gmsg1     := hcy_group_encrypt(v_grp_e1, '冬日聯名禮盒首批 200 盒包材進倉', 'room:giftbox-2026');
    v_grp_e1    := v_gmsg1->'state';
    v_gdec1     := hcy_group_decrypt(v_xk_grp_e1, v_gmsg1->'frame', 'room:giftbox-2026');
    v_xk_grp_e1 := v_gdec1->'state';

    v_grp_e2 := hcy_group_rotate(v_grp_e1, 2);
    v_gmsg2  := hcy_group_encrypt(v_grp_e2, '新批發底價與供應商匯款帳號已更新', 'room:giftbox-2026');
    BEGIN
        PERFORM hcy_group_decrypt(v_xk_grp_e1, v_gmsg2->'frame', 'room:giftbox-2026');
    EXCEPTION WHEN OTHERS THEN
        v_xk_blocked := true;
    END;
    IF NOT v_xk_blocked THEN
        RAISE EXCEPTION 'Ex-staff should NOT decrypt epoch 2 group message';
    END IF;

    -- Out-of-order Double Ratchet (seq 2, 0, 1) + replay block + 128-bit window
    v_hq_pk := hcy_prekey_keygen('heqing@tiangeng.tw', 'pk-hq-2026');
    v_init  := hcy_session_init('xiaolan@shanlan.tw', v_hq_pk->'pk_bundle');
    v_acc   := hcy_session_accept('heqing@tiangeng.tw', v_hq_pk->'sk_bundle', v_init->'handshake_msg');
    v_xl_st := v_init->'state';
    v_hq_st := v_acc->'state';

    v_f0 := hcy_ratchet_encrypt(v_xl_st, '報價 0：濾掛咖啡拆帳 340 元', 'dm:xl-hq'); v_xl_st := v_f0->'state';
    v_f1 := hcy_ratchet_encrypt(v_xl_st, '報價 1：柚子茶拆帳 280 元', 'dm:xl-hq');   v_xl_st := v_f1->'state';
    v_f2 := hcy_ratchet_encrypt(v_xl_st, '報價 2：禮盒包材共用 60 元', 'dm:xl-hq'); v_xl_st := v_f2->'state';

    v_d2 := hcy_ratchet_decrypt(v_hq_st, v_f2->'frame', 'dm:xl-hq'); v_hq_st := v_d2->'state';
    v_d0 := hcy_ratchet_decrypt(v_hq_st, v_f0->'frame', 'dm:xl-hq'); v_hq_st := v_d0->'state';
    v_d1 := hcy_ratchet_decrypt(v_hq_st, v_f1->'frame', 'dm:xl-hq'); v_hq_st := v_d1->'state';
    IF (v_d1->>'plaintext') <> '報價 1：柚子茶拆帳 280 元' THEN
        RAISE EXCEPTION 'Out-of-order skipped key decryption mismatch';
    END IF;

    BEGIN
        PERFORM hcy_ratchet_decrypt(v_hq_st, v_f1->'frame', 'dm:xl-hq');
    EXCEPTION WHEN OTHERS THEN
        v_replay_hit := true;
    END;
    IF NOT v_replay_hit THEN
        RAISE EXCEPTION 'Double Ratchet replay was not blocked';
    END IF;

    v_rw     := hcy_replay_check('{}'::jsonb, 2, 128);
    v_rw     := hcy_replay_check(v_rw->'state', 0, 128);
    v_rw     := hcy_replay_check(v_rw->'state', 1, 128);
    v_rw_dup := hcy_replay_check(v_rw->'state', 1, 128);
    IF (v_rw_dup->>'accepted')::boolean THEN
        RAISE EXCEPTION '128-bit replay window failed to reject duplicate seq 1';
    END IF;

    RAISE NOTICE '[TIER 1 PASS] Offboarded CRL=cert_revoked, Epoch 2 blocked=%, Out-of-order 2->0->1 OK, Replay blocked=%',
        v_xk_blocked, v_replay_hit;

    -- =========================================================================
    -- TIER 2: 島嶼百貨 (Fake CEO 12.8M Blocked + 2-of-2 3.5M Multi-Sig Approved)
    -- =========================================================================
    v_t2_ca   := dgj_ca_keygen('Island Mall Corp', 'ca-island-2026');
    v_fake_ca := dgj_ca_keygen('Island Mall Corp', 'ca-attacker');
    v_ceo     := dgj_member_keygen('ceo@island.tw', '許董事長', 'CEO', 'Exec', 'k-ceo');
    v_cfo     := dgj_member_keygen('cfo@island.tw', '淑芬', 'CFO', 'Finance', 'k-cfo');
    v_scammer := dgj_member_keygen('ceo@island.tw', '許董事長', 'CEO', 'Exec', 'k-scam');

    v_ceo_cert  := dgj_issue_cert(v_t2_ca->>'sk', 'Island Mall Corp', 'ceo@island.tw', '許董事長', 'CEO', 'Exec', v_ceo->>'pk', 50000000, v_now - 3600, v_now + 86400*180, 'ser-ceo-01');
    v_cfo_cert  := dgj_issue_cert(v_t2_ca->>'sk', 'Island Mall Corp', 'cfo@island.tw', '淑芬', 'CFO', 'Finance', v_cfo->>'pk', 20000000, v_now - 3600, v_now + 86400*180, 'ser-cfo-01');
    v_fake_cert := dgj_issue_cert(v_fake_ca->>'sk', 'Island Mall Corp', 'ceo@island.tw', '許董事長', 'CEO', 'Exec', v_scammer->>'pk', 50000000, v_now - 3600, v_now + 86400*180, 'ser-scam-99');

    -- Forged urgent wire directive: NT 12,800,000
    v_fake_dir := dgj_sign_directive(v_scammer->>'sk', v_fake_cert, 'WIRE_TRANSFER', '{"amount_twd":12800000,"acct":"998-001-FAKE"}'::jsonb, 'nonce-scam-1', v_now, v_now + 600);
    v_fake_ver := dgj_verify_directive(v_fake_dir, v_t2_ca->>'pk', v_now, dgj_revoke_list_sign(v_t2_ca->>'sk', 'Island Mall Corp', '[]'::jsonb, v_now, 1), 'CEO');
    IF (v_fake_ver->>'valid')::boolean THEN
        RAISE EXCEPTION 'Forged CEO directive MUST be rejected';
    END IF;

    -- Legitimate 2-of-2 multi-signature supplier wire: NT 3,500,000
    v_prop     := dgj_proposal_create('prop-2026-350w', 'SUPPLIER_WIRE', '{"supplier":"山嵐×田埂聯名專戶","amount_twd":3500000}'::jsonb, 2, '["CEO","CFO"]'::jsonb, 3500000, v_now, v_now + 3600);
    v_sig_ceo  := dgj_proposal_sign(v_prop, v_ceo->>'sk', v_ceo_cert, 'APPROVE', v_now + 10, '核准首批冬季禮盒貨款');
    v_sig_cfo  := dgj_proposal_sign(v_prop, v_cfo->>'sk', v_cfo_cert, 'APPROVE', v_now + 25, '帳務覆核無誤');
    v_prop_ver := dgj_proposal_verify(v_prop, jsonb_build_array(v_sig_ceo, v_sig_cfo), v_t2_ca->>'pk', v_now + 30, dgj_revoke_list_sign(v_t2_ca->>'sk', 'Island Mall Corp', '[]'::jsonb, v_now, 1));
    IF NOT (v_prop_ver->>'approved')::boolean THEN
        RAISE EXCEPTION '2-of-2 legitimate proposal should be approved, got %', v_prop_ver;
    END IF;

    RAISE NOTICE '[TIER 2 PASS] Forged 12.8M valid=%, error=%, Legitimate 3.5M 2-of-2 approved=% (%/% )',
        v_fake_ver->>'valid', COALESCE(v_fake_ver->>'error', v_fake_ver->>'reason', v_fake_ver::text), v_prop_ver->>'approved', v_prop_ver->>'approve_count', v_prop_ver->>'threshold';

    -- =========================================================================
    -- TIER 3: 海風戶外用品集團 (hufu PQ Archive Zero-Plaintext + BLAKE3 Chains)
    -- =========================================================================
    v_archive_kp := hfu_kem_keygen('seabreeze-archive-2026');
    v_sealed_1   := hfu_seal((v_f1->'frame')::text, v_archive_kp->>'pk', 'room:tpe-tyo-muc', 'seabreeze-archive-2026');
    v_sealed_2   := hfu_seal((v_gmsg2->'frame')::text, v_archive_kp->>'pk', 'room:giftbox-2026', 'seabreeze-archive-2026');

    INSERT INTO book21_sealed_archive(tier, room_id, sealed_blob) VALUES
        ('tier1', 'dm:xl-hq', v_sealed_1),
        ('tier3', 'room:tpe-tyo-muc', v_sealed_2);

    SELECT count(*) INTO v_plain_hits
    FROM book21_sealed_archive
    WHERE sealed_blob LIKE '%柚子茶%' OR sealed_blob LIKE '%批發底價%' OR sealed_blob LIKE '%3500000%';
    IF v_plain_hits <> 0 THEN
        RAISE EXCEPTION 'Plaintext leaked into archive table';
    END IF;

    v_opened_1 := hfu_open(v_sealed_1, v_archive_kp->>'sk', 'room:tpe-tyo-muc');
    IF v_opened_1 <> (v_f1->'frame')::text THEN
        RAISE EXCEPTION 'hfu_open roundtrip mismatch';
    END IF;

    -- BLAKE3 transcript hash chain
    v_tx1    := hcy_transcript_link(v_tx0, v_f0->'frame'->>'frame_digest', 'yuan-xmpp-tx');
    v_tx2    := hcy_transcript_link(v_tx1, v_f1->'frame'->>'frame_digest', 'yuan-xmpp-tx');
    v_tx_ver := hcy_transcript_verify(
        jsonb_build_array(
            jsonb_build_object('prev_hash', v_tx0, 'frame_digest', v_f0->'frame'->>'frame_digest', 'expected_hash', v_tx1),
            jsonb_build_object('prev_hash', v_tx1, 'frame_digest', v_f1->'frame'->>'frame_digest', 'expected_hash', v_tx2)
        ),
        'yuan-xmpp-tx'
    );

    -- BLAKE3 audit hash chain
    v_au1    := dgj_audit_link(v_au0, jsonb_build_object('event', 'FAKE_DIRECTIVE_BLOCKED', 'amount_twd', 12800000), 'yuan-xmpp-audit');
    v_au2    := dgj_audit_link(v_au1, jsonb_build_object('event', 'MULTISIG_APPROVED', 'amount_twd', 3500000), 'yuan-xmpp-audit');
    v_au_ver := dgj_audit_verify(
        jsonb_build_array(
            jsonb_build_object('prev_hash', v_au0, 'record', jsonb_build_object('event', 'FAKE_DIRECTIVE_BLOCKED', 'amount_twd', 12800000), 'hash', v_au1),
            jsonb_build_object('prev_hash', v_au1, 'record', jsonb_build_object('event', 'MULTISIG_APPROVED', 'amount_twd', 3500000), 'hash', v_au2)
        ),
        'yuan-xmpp-audit'
    );

    IF NOT (v_tx_ver->>'valid')::boolean OR NOT (v_au_ver->>'valid')::boolean THEN
        RAISE EXCEPTION 'BLAKE3 chain verification failed';
    END IF;

    RAISE NOTICE '[TIER 3 PASS] Archive plaintext_hits=%, hfu_open=OK, transcript_chain valid=%, audit_chain valid=%',
        v_plain_hits, v_tx_ver->>'valid', v_au_ver->>'valid';
END $$;

SELECT id, tier, room_id, left(sealed_blob, 48) || '...' AS sealed_preview, length(sealed_blob) AS blob_bytes
FROM book21_sealed_archive
ORDER BY id;
