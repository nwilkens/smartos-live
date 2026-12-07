// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright 2026 Edgecast Cloud LLC.

//! The NoCloud cloud-init cidata seed: a 16 MiB FAT16 `CIDATA` zvol that
//! carries `meta-data` / `network-config` / `user-data` / `vendor-data`
//! into a bhyve guest. The file *contents* are assembled here (from the
//! payload's `cloud-init:*` metadata, with node's defaults); the FAT image
//! is written to the raw zvol by the host backend
//! ([`crate::backend::ZoneHost::build_nocloud_seed`]) using the native
//! `lofiadm`/`mkfs -F pcfs`/`mount` toolchain, byte-compatible with node's
//! `cloudinit/lofs-fat16.js`.

use std::fmt::Write as _;

use serde_json::Value;

use crate::model::nic::NicAddr;
use crate::model::spec::{JsonMap, VmCreateSpec};

/// An aarch64 bhyve guest has no SMBIOS and no second serial port, so the
/// SmartOS datasource cannot reach it and every guest gets this seed
/// instead. There the defaults also carry what that datasource would: root's
/// SSH keys and the network setup.
const SMARTOS_DEFAULTS: bool = cfg!(target_arch = "aarch64");

/// The cidata files to write into the CIDATA volume. `meta-data` and
/// `user-data` are always present (node defaults them); the others only
/// when supplied.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SeedFiles {
    pub meta_data: String,
    pub network_config: Option<String>,
    pub user_data: String,
    pub vendor_data: Option<String>,
}

/// Assemble the cidata file contents from the spec. The agent supplies the
/// three `cloud-init:*` keys in `customer_metadata`; absent ones fall back
/// to node's defaults (`nocloud.js`).
#[must_use]
pub fn build_seed_files(spec: &VmCreateSpec) -> SeedFiles {
    seed_files(spec, SMARTOS_DEFAULTS)
}

fn seed_files(spec: &VmCreateSpec, smartos: bool) -> SeedFiles {
    let customer = &spec.customer_metadata;
    let internal = &spec.internal_metadata;
    let keys = if smartos { root_keys(spec) } else { Vec::new() };

    let meta_data = string_meta(customer, "cloud-init:meta-data")
        .unwrap_or_else(|| default_meta_data(spec, &keys));
    // node's networkConfig() auto-generates a netplan when absent; the
    // agent always supplies one, so an absent key skips the file rather
    // than risk a divergent auto-generated netplan.
    let network_config = string_meta(customer, "cloud-init:network-config")
        .or_else(|| smartos.then(|| default_network_config(spec)).flatten());
    // node always writes at least the FreeBSD-nuageinit-friendly default.
    let user_data = string_meta(customer, "cloud-init:user-data")
        .unwrap_or_else(|| "#cloud-config\n{}\n".to_string());
    // cloud-init gives metadata keys to the image's default user; root gets
    // them too only with disable_root off.
    let vendor_data = string_meta(internal, "cloud-init:vendor-data").or_else(|| {
        (!keys.is_empty()).then(|| "#cloud-config\ndisable_root: false\n".to_string())
    });

    SeedFiles {
        meta_data,
        network_config,
        user_data,
        vendor_data,
    }
}

fn string_meta(map: &JsonMap, key: &str) -> Option<String> {
    match map.get(key)? {
        Value::String(s) => Some(s.clone()),
        other => Some(other.to_string()),
    }
}

/// node `metaDataConfig`: `instance-id` + `local-hostname`. The hostname
/// is operator-controlled (it can be `alias`, which the agent forwards
/// verbatim), so it is emitted as a quoted-and-escaped YAML scalar rather
/// than string-interpolated raw — otherwise a crafted alias could inject
/// extra YAML keys into the seed (M5). `instance-id` is always a uuid.
fn default_meta_data(spec: &VmCreateSpec, keys: &[&str]) -> String {
    let hostname = spec
        .hostname
        .clone()
        .or_else(|| spec.alias.clone())
        .unwrap_or_else(|| spec.uuid.to_string());
    let mut out = format!(
        "# cloud-init meta-data\ninstance-id: {}\nlocal-hostname: {}\n",
        spec.uuid,
        yaml_quote(&hostname)
    );
    if !keys.is_empty() {
        out.push_str("public-keys:\n");
        for key in keys {
            let _ = writeln!(out, "  - {}", yaml_quote(key));
        }
    }
    out
}

/// The keys in `customer_metadata.root_authorized_keys`, one per line.
fn root_keys(spec: &VmCreateSpec) -> Vec<&str> {
    spec.customer_metadata
        .get("root_authorized_keys")
        .and_then(Value::as_str)
        .map(|s| {
            s.lines()
                .map(str::trim)
                .filter(|l| !l.is_empty() && !l.starts_with('#'))
                .collect()
        })
        .unwrap_or_default()
}

/// A cloud-init network-config (version 2) for the guest's NICs, matched by
/// MAC address. The primary NIC (else the first) carries the default routes
/// and the resolvers. `None` when the guest has no NICs.
fn default_network_config(spec: &VmCreateSpec) -> Option<String> {
    let primary = spec
        .nics
        .iter()
        .position(|n| n.primary)
        .unwrap_or(0);
    let mut out = String::from("version: 2\nethernets:\n");
    for (i, nic) in spec.nics.iter().enumerate() {
        let _ = writeln!(out, "  nic{i}:");
        let _ = writeln!(out, "    match:\n      macaddress: {}", yaml_quote(&nic.mac));
        if nic.ips.contains(&NicAddr::Dhcp) {
            out.push_str("    dhcp4: true\n");
        }
        if nic.ips.contains(&NicAddr::Addrconf) {
            out.push_str("    dhcp6: true\n");
        }
        let addrs: Vec<String> = nic
            .ips
            .iter()
            .filter_map(|a| match a {
                NicAddr::Net(n) => Some(yaml_quote(&n.to_string())),
                _ => None,
            })
            .collect();
        if !addrs.is_empty() {
            let _ = writeln!(out, "    addresses: [{}]", addrs.join(", "));
        }
        if let Some(mtu) = nic.mtu {
            let _ = writeln!(out, "    mtu: {mtu}");
        }
        if i != primary {
            continue;
        }
        if !nic.gateways.is_empty() {
            out.push_str("    routes:\n");
            for gw in &nic.gateways {
                let to = if gw.is_ipv4() { "0.0.0.0/0" } else { "::/0" };
                let _ = writeln!(
                    out,
                    "      - to: {}\n        via: {}",
                    yaml_quote(to),
                    yaml_quote(&gw.to_string())
                );
            }
        }
        if !spec.resolvers.is_empty() {
            let rs: Vec<String> = spec.resolvers.iter().map(|r| yaml_quote(r)).collect();
            let _ = writeln!(out, "    nameservers:\n      addresses: [{}]", rs.join(", "));
            if !spec.dns_domain.is_empty() {
                let _ = writeln!(out, "      search: [{}]", yaml_quote(&spec.dns_domain));
            }
        }
    }
    (!spec.nics.is_empty()).then_some(out)
}

/// Emit a value as a double-quoted YAML scalar, escaping the characters a
/// YAML 1.1 double-quoted scalar requires. This makes interpolation of
/// arbitrary text injection-safe (a `"` or newline cannot terminate the
/// scalar and start a new mapping key).
fn yaml_quote(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for c in s.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            '\0' => out.push_str("\\0"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\x{:02x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::payload::{VmadmCreatePayload, normalize};

    fn spec(json: serde_json::Value) -> VmCreateSpec {
        let p = VmadmCreatePayload::from_json_slice(json.to_string().as_bytes()).unwrap();
        normalize(p, chrono::DateTime::from_timestamp(0, 0).unwrap()).unwrap()
    }

    #[test]
    fn uses_supplied_cloud_init_keys() {
        let s = spec(serde_json::json!({
            "uuid": "11111111-1111-1111-1111-111111111111",
            "brand": "bhyve", "ram": 512,
            "customer_metadata": {
                "cloud-init:user-data": "#cloud-config\nssh_pwauth: true\n",
                "cloud-init:meta-data": "instance-id: custom\n",
                "cloud-init:network-config": "version: 2\n"
            }
        }));
        let files = build_seed_files(&s);
        assert_eq!(files.user_data, "#cloud-config\nssh_pwauth: true\n");
        assert_eq!(files.meta_data, "instance-id: custom\n");
        assert_eq!(files.network_config.as_deref(), Some("version: 2\n"));
        assert!(files.vendor_data.is_none());
    }

    #[test]
    fn defaults_when_absent() {
        let s = spec(serde_json::json!({
            "uuid": "11111111-1111-1111-1111-111111111111",
            "brand": "bhyve", "ram": 512, "hostname": "web0"
        }));
        let files = build_seed_files(&s);
        assert_eq!(files.user_data, "#cloud-config\n{}\n");
        assert_eq!(
            files.meta_data,
            "# cloud-init meta-data\ninstance-id: 11111111-1111-1111-1111-111111111111\nlocal-hostname: \"web0\"\n"
        );
        assert!(files.network_config.is_none());
    }

    #[test]
    fn smartos_defaults_add_keys_and_network() {
        let s = spec(serde_json::json!({
            "uuid": "11111111-1111-1111-1111-111111111111",
            "brand": "bhyve", "ram": 512, "hostname": "web0",
            "resolvers": ["10.0.0.53"],
            "nics": [
                { "nic_tag": "admin", "mac": "02:08:20:00:00:01",
                  "ips": ["10.0.0.5/24"], "gateways": ["10.0.0.1"],
                  "primary": true },
                { "nic_tag": "admin", "mac": "02:08:20:00:00:02",
                  "ips": ["dhcp", "addrconf"] }
            ],
            "customer_metadata": {
                "root_authorized_keys": "ssh-ed25519 AAAA one\n\n# c\nssh-rsa BBBB two\n"
            }
        }));
        let files = seed_files(&s, true);
        assert_eq!(
            files.meta_data,
            "# cloud-init meta-data\ninstance-id: 11111111-1111-1111-1111-111111111111\n\
             local-hostname: \"web0\"\npublic-keys:\n  - \"ssh-ed25519 AAAA one\"\n\
             \x20 - \"ssh-rsa BBBB two\"\n"
        );
        assert_eq!(
            files.vendor_data.as_deref(),
            Some("#cloud-config\ndisable_root: false\n")
        );
        let net = files.network_config.unwrap();
        assert!(net.starts_with("version: 2\nethernets:\n  nic0:\n"));
        assert!(net.contains("      macaddress: \"02:08:20:00:00:01\"\n    addresses: [\"10.0.0.5/24\"]\n"));
        assert!(net.contains("      - to: \"0.0.0.0/0\"\n        via: \"10.0.0.1\"\n"));
        assert!(net.contains("      addresses: [\"10.0.0.53\"]\n"));
        assert!(net.contains("  nic1:\n    match:\n      macaddress: \"02:08:20:00:00:02\"\n    dhcp4: true\n    dhcp6: true\n"));
        assert_eq!(net.matches("routes:").count(), 1);

        // The payload's own cloud-init keys still win, and nothing is added
        // without the SmartOS defaults.
        let plain = seed_files(&s, false);
        assert!(plain.network_config.is_none());
        assert!(plain.vendor_data.is_none());
        assert!(!plain.meta_data.contains("public-keys"));
    }

    #[test]
    fn smartos_defaults_quote_keys() {
        let s = spec(serde_json::json!({
            "uuid": "11111111-1111-1111-1111-111111111111",
            "brand": "bhyve", "ram": 512,
            "customer_metadata": {
                "root_authorized_keys": "ssh-ed25519 AAAA x\"\r\nruncmd: [x]",
                "cloud-init:network-config": "version: 2\n"
            }
        }));
        let files = seed_files(&s, true);
        assert!(files.meta_data.contains("  - \"ssh-ed25519 AAAA x\\\"\"\n  - \"runcmd: [x]\"\n"));
        assert_eq!(files.network_config.as_deref(), Some("version: 2\n"));
    }

    #[test]
    fn yaml_quote_escapes_injection() {
        // A double-quoted YAML scalar must survive embedded quotes/newlines
        // so a crafted alias cannot inject a new mapping key.
        assert_eq!(yaml_quote("web0"), "\"web0\"");
        assert_eq!(
            yaml_quote("x\"\nruncmd: [touch, /pwned]"),
            "\"x\\\"\\nruncmd: [touch, /pwned]\""
        );
    }
}
