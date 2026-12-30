# Heck Yeah TV — SwiftData Schema

Date drafted: November 23, 2026
Updated: November 28, 2026 (ChannelProvider replaces `Channel.deviceId` and `ChannelBundleDevice`)
Updated: November 29, 2026 (Channel links to ChannelProvider by `providerId` only; the relationship was removed for import performance)

Current schema: `SchemaV1` (version 1.0.0), aliased as `HeckYeahSchema` in `SchemaCurrent.swift`.

Source: `HeckYeahTV/Source/Common/Data/SwiftData/SwiftDataModels`

## Entity Relationship Diagram

![SwiftData ERD](SwiftDataSchema-ERD.svg)

Solid lines are SwiftData `@Relationship` properties. Dotted lines are logical links joined by identifier only (no `@Relationship`).

### Key: How to Read a Relationship Line

Every relationship in the diagram is written as `ModelA <left end><line><right end> ModelB`.

Take this line from the diagram as an example:

```text
ChannelBundle ||--o{ BundleEntry
```

Split it into its three pieces:

```text
ChannelBundle   ||        --         o{    BundleEntry
                 │         │          │
                 │         │          └── Right end: describes BundleEntry  → "zero or many"
                 │         └───────────── Line:      solid                  → SwiftData @Relationship
                 └─────────────────────── Left end:  describes ChannelBundle → "exactly one"
```

**Rule:** each end marker describes the model it is touching, not the model on the far side.

Read it out loud in both directions:

- One `ChannelBundle` has **zero or many** `BundleEntry` instances.
- Each `BundleEntry` belongs to **exactly one** `ChannelBundle`.

#### The Characters

Each end marker is two characters. Each character has one meaning:

```text
|   means  one      (drawn as a bar)
o   means  zero     (drawn as a circle)
{   means  many     (drawn as a crow's foot, on the right end)
}   means  many     (drawn as a crow's foot, on the left end)
```

The two characters are a minimum and a maximum. The character next to the line is the minimum; the character next to the model is the maximum.

```text
Left end   Right end   Minimum   Maximum   Meaning
--------   ---------   -------   -------   ------------
  ||          ||        one       one      exactly one
  |o          o|        zero      one      zero or one
  }o          o{        zero      many     zero or many
  }|          |{        one       many     one or many
```

#### The Line

```text
--   solid line    A SwiftData @Relationship property.
..   dotted line   A logical link: a stored identifier that matches another model's id, with no @Relationship.
```

#### All Relationship Lines in This Diagram, Read Out Loud

```text
ChannelBundle    ||--o{  BundleEntry            One bundle has zero or many entries. Each entry belongs to exactly one bundle.
Channel          |o--o{  BundleEntry            One channel has zero or many entries. Each entry points to zero or one channel
                                                (zero when the channel was removed from the catalog).
Channel          ||--o{  RecentlyViewedChannel  One channel has zero or many recently viewed records. Each record points to exactly one channel.
ChannelProvider  ||..o{  Channel                One provider supplies zero or many channels (matched by Channel.providerId).
                                                Each channel comes from exactly one provider. No @Relationship, see Structural Notes.
ChannelProvider  ||--o|  HomeRunDevice          A tuner provider has one HomeRunDevice detail. Each detail belongs to exactly one provider.
ChannelProvider  ||--o|  IPTVSource             An IPTV provider has one IPTVSource detail. Each detail belongs to exactly one provider.
ChannelProvider  ||--o{  ChannelBundleProvider  One provider has zero or many bundle links. Each link belongs to exactly one provider.
ChannelBundle    ||--o{  ChannelBundleProvider  One bundle has zero or many provider links. Each link belongs to exactly one bundle.
Channel          ||..o{  ChannelProgram         One channel has zero or many programs (matched by ChannelProgram.channelId).
Country          |o..o{  Channel                One country has zero or many channels. Each channel has zero or one country
                                                (Channel.country is optional).
```

```mermaid
erDiagram
    ChannelBundle ||--o{ BundleEntry : "bundleEntries (cascade)"
    Channel |o--o{ BundleEntry : "bundleEntries (nullify)"
    Channel ||--o{ RecentlyViewedChannel : "recentlyViewedEntries (cascade)"
    ChannelProvider ||--o| HomeRunDevice : "homeRunDevice (cascade)"
    ChannelProvider ||--o| IPTVSource : "iptvSource (cascade)"
    ChannelProvider ||--o{ ChannelBundleProvider : "bundleAssociations (cascade)"
    ChannelBundle ||--o{ ChannelBundleProvider : "providerAssociations (cascade)"

    ChannelProvider ||..o{ Channel : "Channel.providerId"
    Channel ||..o{ ChannelProgram : "ChannelProgram.channelId"
    Country |o..o{ Channel : "Channel.country"

    Channel {
        ChannelId id PK "unique"
        String guideId "optional"
        String sortHint
        String title
        String number "optional"
        CountryCodeId country "optional"
        ProgramCategory_array categories "enum, unique values"
        LanguageCodeId_array languages
        URL url
        URL logoURL "optional"
        StreamQuality quality "enum"
        Bool hasDRM
        ChannelProviderId providerId FK "Int, indexed"
    }
    ChannelBundle {
        ChannelBundleId id PK "unique"
        String name
    }
    BundleEntry {
        BundleEntryId id PK "unique, hash of bundleId and channelId"
        ChannelId channelId "retained when Channel is deleted"
        String sortHint
        Bool isFavorite
    }
    ChannelBundleProvider {
        ChannelBundleProviderId id PK "stableHashHex(bundle.id, String(provider.id))"
    }
    ChannelProvider {
        ChannelProviderId id PK "Int, app-assigned max(id) + 1"
        ChannelProviderType providerType "enum: iptv, hdHomeRun"
        String name
        String providerDescription "optional"
        URL sourceURL
        Bool isEnabled "user's choice"
        Bool isOffline
        Date dateAdded
        Date lastRefreshed "optional"
    }
    HomeRunDevice {
        HDHomeRunDeviceId deviceId PK "unique"
        String modelNumber
        String firmwareName
        String firmwareVersion
        String deviceAuth
        URL lineupURL
        Int tunerCount
    }
    IPTVSource {
        IPTVSourceKey sourceKey PK "unique, e.g. iptv-org"
        IPTVSourceFormat format "enum: iptvOrgAPI, m3u"
        URL playlistURL
        URL guideURL "optional"
    }
    ChannelProgram {
        ChannelProgramId id PK "hash of channelId and startTime"
        ChannelId channelId
        Date startTime
        Date endTime
        Int first "optional"
        String title
        String episodeNumber "optional"
        String episodeTitle "optional"
        String synopsis "optional"
        Date originalAirDate "optional"
        URL programImageURL "optional"
        Int recordingRule "optional"
        ProgramCategory_array categories "enum, unique values"
    }
    Country {
        CountryCodeId code PK "unique"
        String name
        String_array languages
        String flag
    }
    RecentlyViewedChannel {
        ChannelId channelId PK "unique"
        Date viewedAt
    }
    SchemaVersion {
        UUID id PK "single fixed instance"
        String version
    }
```

## Relationships

| From | Property | To | Cardinality | Delete Rule | Inverse |
|---|---|---|---|---|---|
| ChannelBundle | `bundleEntries` | BundleEntry | 1 → many | cascade | `BundleEntry.channelBundle` |
| BundleEntry | `channelBundle` | ChannelBundle | many → 1 (required) | nullify | — |
| Channel | `bundleEntries` | BundleEntry | 1 → many | nullify | `BundleEntry.channel` |
| BundleEntry | `channel` | Channel | many → 0..1 | nullify | — |
| Channel | `recentlyViewedEntries` | RecentlyViewedChannel | 1 → many | cascade | `RecentlyViewedChannel.channel` |
| RecentlyViewedChannel | `channel` | Channel | many → 1 (required) | noAction | — |
| ChannelProvider | `homeRunDevice` | HomeRunDevice | 1 → 0..1 | cascade | `HomeRunDevice.provider` |
| HomeRunDevice | `provider` | ChannelProvider | 1 → 0..1 (always set by the app) | nullify (default) | `ChannelProvider.homeRunDevice` |
| ChannelProvider | `iptvSource` | IPTVSource | 1 → 0..1 | cascade | `IPTVSource.provider` |
| IPTVSource | `provider` | ChannelProvider | 1 → 0..1 (always set by the app) | nullify (default) | `ChannelProvider.iptvSource` |
| ChannelBundle | `providerAssociations` | ChannelBundleProvider | 1 → many | cascade | `ChannelBundleProvider.bundle` |
| ChannelProvider | `bundleAssociations` | ChannelBundleProvider | 1 → many | cascade | `ChannelBundleProvider.provider` |
| ChannelBundleProvider | `bundle` | ChannelBundle | many → 1 (required) | nullify | `ChannelBundle.providerAssociations` |
| ChannelBundleProvider | `provider` | ChannelProvider | many → 1 (required) | nullify | `ChannelProvider.bundleAssociations` |

## Logical (Identifier-Only) Links

| From | Field | To | Notes |
|---|---|---|---|
| Channel | `providerId` | ChannelProvider.`id` | The only link from a channel to its provider (indexed). `Channel.provider` in `Channel+MainActorViewModel.swift` is a computed lookup by this id, not a relationship. |
| ChannelProgram | `channelId` | Channel.`id` | Guide schedule for a channel. |
| Channel | `country` | Country.`code` | ISO 3166-1 alpha-2 code. |
| BundleEntry | `channelId` | Channel.`id` | Mirrors `channel`; preserved so an orphaned entry can be re-linked when the channel returns to the catalog. |

## Unique Constraints and Indexes

| Model | Unique | Indexes |
|---|---|---|
| BundleEntry | `id` | `[sortHint, id]`, `[id]` |
| Channel | `id` | `[sortHint, id]`, `[id]`, `[providerId]` |
| ChannelBundle | `id` | `[id]` |
| ChannelBundleProvider | `id` | `[id]` |
| ChannelProgram | `id` | `[id]`, `[channelId, startTime]`, `[endTime]` |
| ChannelProvider | `id` | `[id]`, `[isEnabled, id]` |
| Country | `code` | `[code]` |
| HomeRunDevice | `deviceId` | `[deviceId]` |
| IPTVSource | `sourceKey` | `[sourceKey]` |
| RecentlyViewedChannel | `channelId` | `[viewedAt]` |
| SchemaVersion | `id` | `[id]` |

## Value Types

`StreamQuality` (enum, stored on `Channel.quality`)

| Case | Meaning |
|---|---|
| `sd` | Standard Definition (≤ 480p) |
| `fhd` | Full HD (1080p) |
| `uhd4k` | Ultra HD 4K (~3840×2160) |
| `uhd8k` | Ultra HD 8K (~7680×4320) |
| `unknown` | Not reported / cannot be inferred |

`ChannelProviderType` (enum, stored on `ChannelProvider.providerType`)

| Case | Meaning | Detail model | Lineup in bundles |
|---|---|---|---|
| `iptv` | Channels streamed from an internet source | `IPTVSource` | Hand picked per bundle |
| `hdHomeRun` | Channels from a network attached HDHomeRun tuner | `HomeRunDevice` | Full lineup synced into linked bundles (`syncsFullLineup`) |

`IPTVSourceFormat` (enum, stored on `IPTVSource.format`): `iptvOrgAPI` (the iptv-org JSON API), `m3u` (an M3U playlist).

`ProgramCategory` (String enum, stored as an array on `Channel.categories` and `ChannelProgram.categories`): the app's fixed list of 25 categories. `animation`, `arts`, `auto`, `business`, `comedy`, `cooking`, `documentary`, `drama`, `education`, `family`, `legislative` (Government), `kids`, `lifestyle`, `movies`, `music`, `news`, `outdoor`, `reality`, `religious`, `science` (Science & Tech), `shop` (Shopping), `sports`, `talk`, `travel`, `weather`. Names shown to the user come from `localizedName`.

- Raw values are shared with the guide service, which maps IPTV programs onto them. Never rename one; only add new ones.
- `ProgramCategoryMapper` maps the rest: iptv-org channel categories (IPTV channels) and HDHomeRun program `Filter` values. HDHomeRun channels have none.
- Arrays never repeat a value (`ProgramCategory.unique`, applied in both models' initializers), and an empty array means no category. A channel's categories mean it only shows that kind of content.
- `#Predicate` can't search these arrays, so category filters run in memory after the fetch.

Identifier type aliases (`SchemaCurrent.swift`): `BundleEntryId`, `ChannelBundleId`, `ChannelBundleProviderId`, `ChannelId`, `ChannelProgramId`, `CountryCodeId`, `LanguageCodeId`, `IPTVSourceKey` are all `String`. `ChannelProviderId` is `Int`.

## Structural Notes

- **Channel** is the master catalog and the hub of the graph.
- **ChannelProvider** is where channels come from: an IPTV catalog or an HDHomeRun tuner. It holds the common attributes, and the type specific ones live in a 1:1 detail model (**HomeRunDevice** or **IPTVSource**). Supporting a new kind of provider means a new `ChannelProviderType` case and a new detail model.
- **ChannelProvider.id** is an `Int` the app assigns as `max(id) + 1` (SwiftData has no auto-increment). Providers are only created by the pre-import boot task (IPTV) and `HomeRunImporter` (tuners), so two contexts never race for an id. Imports find providers again by their natural keys (`HomeRunDevice.deviceId`, `IPTVSource.sourceKey`).
- **BundleEntry** is the join between `ChannelBundle` and `Channel` (many-to-many), carrying `isFavorite` and `sortHint`.
- **ChannelBundleProvider** is the join between `ChannelBundle` and `ChannelProvider` (many-to-many). Deleting either side cascades to the join rows.
- **Channel → ChannelProvider is an identifier-only link (`Channel.providerId`), on purpose.** Around 10k IPTV channels share one provider. As a SwiftData relationship, every channel insert, upsert and save had to maintain the provider's inverse to-many array, which made the IPTV import much slower. Rule of thumb: don't model relationships from a small parent to a large child collection; store an indexed FK and join on it.
- Deleting a **ChannelProvider** cascades to its detail model and its bundle links. Its channels aren't covered by the cascade (there's no relationship), so `delete(channelProvider:)` deletes them explicitly, one object at a time. Any leftovers are removed by the tuner import's orphan cleanup (`HomeRunImporter.deleteOrphanedTunerChannels`), which deletes channels whose `providerId` no longer exists or is offline. Bundle entries survive (`Channel.bundleEntries` is nullify), so they re-link if the channel returns.
- Channels are always deleted per object, never with `delete(model:where:)`. A batch delete skips the delete rules. Main-thread code also reads bundle membership from the store (`BundleEntryPredicate`), never by walking `entry.channel` on loaded entries: after a background import deletes channels, a loaded entry can still point at a deleted channel, and reading it is fatal.
- **ChannelProgram**, **Country**, the `Channel.providerId` link, and the `BundleEntry.channelId` mirror are not modeled as relationships, so deletes do not propagate across them.
- **SchemaVersion** is a single-instance model holding the schema version string for inspecting the SQLite store directly. Rotating its UUID (here and in `SwiftDataStack.isLegacyStore`) makes existing stores count as legacy, so they are deleted and rebuilt. That's how pre-release schema changes are rolled out to dev stores without a migration.

## Provider and Bundle Rules

These are behaviors the schema supports, decided with the product owner. Change them only deliberately.

- **Visibility:** a bundle shows a channel only when the channel's provider is linked to the bundle (`ChannelBundleProvider`), enabled, and online (`ChannelBundle.visibleProviderIds`). Bundle channel counts use the same rule.
- **Nothing is deleted by state changes:** deactivating, unlinking or going offline only hides channels. Bundle entries and favorites are kept, so undoing the change restores them.
- **Tuners vs. IPTV:** a linked, enabled tuner's whole lineup is synced into the bundle. IPTV channels are hand picked per bundle, and an IPTV link makes them pickable and visible.
- **`isEnabled` is the user's choice** (shown as "Not Used" with Activate / Deactivate in the UI). Discovery never changes it.
- **New tuners** are saved with `isEnabled = false` and get a one-time prompt. Add enables the tuner and links it to every bundle. Not Now leaves it "Not Used", and the user isn't asked again.
- **Links are only created** by the user (Add on the new tuner prompt, or the bundle's provider selection), or when a bundle is created (it links IPTV plus every enabled tuner). Network probes never create or remove links.
- **Offline tuners** keep their provider, links and entries. Their channels leave the catalog until the next successful probe, then re-link.
- **Deleting a tuner** (allowed only while it's offline) removes it entirely. If it's rediscovered later, it's treated as a new tuner.
