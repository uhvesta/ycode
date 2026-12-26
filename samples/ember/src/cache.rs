//! A least-recently-used cache whose entries also expire.
use std::collections::HashMap;
use std::hash::Hash;
use std::time::{Duration, Instant};

use crate::clock::{Clock, System};

/// Why an entry left the cache.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Eviction {
    Expired,
    Capacity,
    Replaced { hits: u64 },
}

#[derive(Debug)]
struct Entry<V> {
    value: V,
    hits: u64,
    used: Instant,
    ttl: Duration,
}

/// Holds up to `capacity` values, dropping the least recently used first.
pub struct Cache<K, V, C = System> {
    entries: HashMap<K, Entry<V>>,
    capacity: usize,
    clock: C,
}

impl<K: Hash + Eq + Clone, V> Cache<K, V> {
    pub const DEFAULT_TTL: Duration = Duration::from_secs(300);

    pub fn new(capacity: usize) -> Self {
        assert!(capacity > 0, "a cache needs room for one entry");
        Self::with_clock(capacity, System)
    }
}

impl<K: Hash + Eq + Clone, V, C: Clock> Cache<K, V, C> {
    pub fn with_clock(capacity: usize, clock: C) -> Self {
        Self { entries: HashMap::with_capacity(capacity), capacity, clock }
    }

    /// Reads a value and marks it as recently used.
    pub fn get(&mut self, key: &K) -> Option<&V> {
        let now = self.clock.now();
        let entry = self.entries.get_mut(key)?;
        if now.duration_since(entry.used) > entry.ttl {
            self.entries.remove(key);
            return None;
        }
        entry.hits += 1;
        entry.used = now;
        self.entries.get(key).map(|e| &e.value)
    }

    /// Stores a value, returning what it pushed out.
    pub fn insert(&mut self, key: K, value: V, ttl: Duration) -> Option<Eviction> {
        let used = self.clock.now();
        let old = self.entries.insert(key, Entry { value, hits: 0, used, ttl });
        if let Some(entry) = old {
            return Some(Eviction::Replaced { hits: entry.hits });
        }
        if self.entries.len() <= self.capacity {
            return None;
        }
        self.evict()
    }

    fn evict(&mut self) -> Option<Eviction> {
        let oldest = self.entries.iter().min_by_key(|(_, e)| e.used);
        let key = oldest.map(|(k, _)| k.clone())?;
        let entry = self.entries.remove(&key)?;
        match self.clock.elapsed(entry.used) {
            idle if idle > entry.ttl => Some(Eviction::Expired),
            _ => Some(Eviction::Capacity),
        }
    }
}
