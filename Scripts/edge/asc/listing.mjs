#!/usr/bin/env node
// Edge IT Vault (iOS): puts the App Store listing into App Store Connect through the API, so it does not depend on
// anyone being signed in to a browser. Only the `submit` command sends a version to App Review, and the workflow
// runs it only when the "submit" box is ticked by hand, after Jeff's go for that release.
//
// Credentials come from the environment (GitHub secrets), never from files in the repo: see lib.mjs.
//
// Commands:
//   node listing.mjs builds <bundle id>
//        lists the latest uploaded builds: version, build number, processing state, export compliance
//   node listing.mjs status <bundle id>
//        read-only: the App Store versions and their review state, and the review submissions with their items.
//        (Apple's API does not return Resolution Center messages; those are read in App Store Connect.)
//   node listing.mjs push <bundle id> <metadata dir> <screenshots dir>
//        sets, from the fastlane-style files in <metadata dir>:
//          app info: name, subtitle, privacy policy URL (en-US), primary and secondary category
//          the version being prepared: version string (from the newest processed build), copyright,
//          description, keywords, promotional text, support and marketing URLs (en-US)
//          App Review contact, demo account name and notes (the demo account PASSWORD is typed in by Jeff in
//          App Store Connect and never passes through here)
//        uploads the screenshots in <screenshots dir> (*.png for 6.9" iPhone, ipad-*.png for 13" iPad), replacing a
//        screenshot with the same file name, and selects the newest processed build for the version.
//        When no version can be edited (the last one was approved), it first creates the next version from the newest
//        processed build's version number. What's New comes from en-US/release_notes.txt.
//   node listing.mjs submit <bundle id>
//        answers export compliance on the selected build with the same answer as the newest earlier build (only if
//        it is not answered yet), then sends the version being prepared to App Review.
//   Env ASC_PLATFORM=MAC_OS works on the Mac app (Edge IT Vault for Safari): all *.png go to the Mac (APP_DESKTOP) set.
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { api, all } from './lib.mjs';

// IOS (the iPhone/iPad app, default) or MAC_OS (Edge IT Vault for Safari).
const PLATFORM = process.env.ASC_PLATFORM || 'IOS';

const read = (dir, name) => {
  const file = path.join(dir, name);
  return fs.existsSync(file) ? fs.readFileSync(file, 'utf8').trim() : undefined;
};

// Drops attributes that are not set, so a missing file never blanks a field in App Store Connect.
const defined = (obj) => Object.fromEntries(Object.entries(obj).filter(([, v]) => v !== undefined && v !== ''));

async function findApp(bundleId) {
  const r = await api('GET', `/apps?filter[bundleId]=${encodeURIComponent(bundleId)}&fields[apps]=name,bundleId`);
  const app = r.data.find((a) => a.attributes.bundleId === bundleId);
  if (!app) throw new Error(`No App Store Connect app with bundle id ${bundleId}`);
  return app;
}

async function latestBuilds(appId, limit = 5) {
  const r = await api(
    'GET',
    `/builds?filter[app]=${appId}&sort=-uploadedDate&limit=${limit}&include=preReleaseVersion` +
      '&fields[builds]=version,uploadedDate,processingState,usesNonExemptEncryption,expired,preReleaseVersion' +
      '&fields[preReleaseVersions]=version',
  );
  const versions = Object.fromEntries((r.included || []).map((v) => [v.id, v.attributes.version]));
  return r.data.map((b) => ({
    id: b.id,
    build: b.attributes.version,
    version: versions[b.relationships?.preReleaseVersion?.data?.id] || '?',
    uploaded: b.attributes.uploadedDate,
    state: b.attributes.processingState,
    encryption: b.attributes.usesNonExemptEncryption,
    expired: b.attributes.expired,
  }));
}

function printBuilds(builds) {
  if (!builds.length) return console.log('No builds uploaded yet.');
  for (const b of builds) {
    const compliance = b.encryption === null || b.encryption === undefined
      ? 'export compliance NOT answered yet (Jeff answers it in App Store Connect > TestFlight)'
      : `export compliance answered (uses non-exempt encryption: ${b.encryption})`;
    console.log(`  ${b.version} (${b.build})  uploaded ${b.uploaded}  ${b.state}${b.expired ? ' EXPIRED' : ''}  ${compliance}`);
  }
}

async function editableVersion(appId) {
  const versions = await all(`/apps/${appId}/appStoreVersions?filter[platform]=${PLATFORM}&limit=50`);
  const editable = ['PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED', 'INVALID_BINARY'];
  const state = (v) => v.attributes.appVersionState || v.attributes.appStoreState;
  const v = versions.find((x) => editable.includes(state(x)));
  if (!v) throw new Error(`No App Store version that can be edited (states: ${versions.map(state).join(', ')})`);
  return v;
}

// The version being prepared, or a new one for `versionString` when every existing version is past review.
async function editableOrNewVersion(appId, versionString) {
  try {
    return await editableVersion(appId);
  } catch (e) {
    if (!versionString) throw e;
    const versions = await all(`/apps/${appId}/appStoreVersions?filter[platform]=${PLATFORM}&limit=50`);
    if (versions.some((v) => v.attributes.versionString === versionString)) throw e;
    const r = await api('POST', '/appStoreVersions', {
      data: {
        type: 'appStoreVersions',
        attributes: { platform: PLATFORM, versionString },
        relationships: { app: { data: { type: 'apps', id: appId } } },
      },
    });
    console.log(`Created App Store version ${versionString}`);
    return r.data;
  }
}

async function enUS(listPath) {
  const list = await all(listPath);
  const loc = list.find((l) => l.attributes.locale === 'en-US');
  if (!loc) throw new Error(`No en-US localization at ${listPath} (found ${list.map((l) => l.attributes.locale).join(', ')})`);
  return loc;
}

async function uploadScreenshots(localizationId, displayType, files) {
  if (!files.length) return console.log(`  ${displayType}: no files, skipped`);
  const sets = await all(`/appStoreVersionLocalizations/${localizationId}/appScreenshotSets`);
  let set = sets.find((s) => s.attributes.screenshotDisplayType === displayType);
  if (!set) {
    set = (await api('POST', '/appScreenshotSets', {
      data: {
        type: 'appScreenshotSets',
        attributes: { screenshotDisplayType: displayType },
        relationships: { appStoreVersionLocalization: { data: { type: 'appStoreVersionLocalizations', id: localizationId } } },
      },
    })).data;
  }
  const existing = await all(`/appScreenshotSets/${set.id}/appScreenshots`);
  for (const file of files) {
    const fileName = path.basename(file);
    const bytes = fs.readFileSync(file);
    const checksum = crypto.createHash('md5').update(bytes).digest('hex');
    const same = existing.find((s) => s.attributes.fileName === fileName);
    if (same && same.attributes.sourceFileChecksum === checksum) {
      console.log(`  ${displayType}: ${fileName} already there, unchanged`);
      continue;
    }
    // Replaces only our own earlier upload of the same file name.
    if (same) await api('DELETE', `/appScreenshots/${same.id}`);
    const shot = (await api('POST', '/appScreenshots', {
      data: {
        type: 'appScreenshots',
        attributes: { fileName, fileSize: bytes.length },
        relationships: { appScreenshotSet: { data: { type: 'appScreenshotSets', id: set.id } } },
      },
    })).data;
    for (const op of shot.attributes.uploadOperations) {
      const headers = Object.fromEntries((op.requestHeaders || []).map((h) => [h.name, h.value]));
      const res = await fetch(op.url, { method: op.method, headers, body: bytes.subarray(op.offset, op.offset + op.length) });
      if (!res.ok) throw new Error(`Upload of ${fileName} failed: ${res.status} ${(await res.text()).slice(0, 300)}`);
    }
    await api('PATCH', `/appScreenshots/${shot.id}`, {
      data: { type: 'appScreenshots', id: shot.id, attributes: { uploaded: true, sourceFileChecksum: checksum } },
    });
    let state = 'UPLOAD_COMPLETE';
    for (let i = 0; i < 20; i++) {
      const s = await api('GET', `/appScreenshots/${shot.id}?fields[appScreenshots]=assetDeliveryState`);
      state = s.data.attributes.assetDeliveryState?.state;
      if (state === 'COMPLETE' || state === 'FAILED') {
        if (state === 'FAILED') throw new Error(`${fileName}: ${JSON.stringify(s.data.attributes.assetDeliveryState.errors)}`);
        break;
      }
      await new Promise((r) => setTimeout(r, 3000));
    }
    console.log(`  ${displayType}: uploaded ${fileName} (${state})`);
  }
}

const [cmd, bundleId, metaDir, shotsDir] = process.argv.slice(2);
switch (cmd) {
  case 'builds': {
    const app = await findApp(bundleId);
    console.log(`${app.attributes.name}: latest builds`);
    printBuilds(await latestBuilds(app.id));
    break;
  }
  case 'status': {
    const app = await findApp(bundleId);
    console.log(`${app.attributes.name} (${app.id}): App Store versions`);
    const versions = await all(`/apps/${app.id}/appStoreVersions?filter[platform]=${PLATFORM}&limit=50`);
    for (const v of versions) {
      const a = v.attributes;
      console.log(`  ${a.versionString}  appVersionState=${a.appVersionState || '-'}  appStoreState=${a.appStoreState || '-'}  release=${a.releaseType || '-'}  created ${a.createdDate}`);
    }
    console.log('Review submissions:');
    const subs = await all(`/reviewSubmissions?filter[app]=${app.id}&filter[platform]=${PLATFORM}&limit=50`);
    if (!subs.length) console.log('  none');
    for (const s of subs) {
      const a = s.attributes;
      console.log(`  ${s.id}  state=${a.state}  submitted ${a.submittedDate || '-'}`);
      const items = await all(`/reviewSubmissions/${s.id}/items?limit=50`);
      for (const i of items) console.log(`    item ${i.id}  state=${i.attributes.state}`);
    }
    printBuilds(await latestBuilds(app.id));
    break;
  }
  case 'push': {
    const app = await findApp(bundleId);
    const en = path.join(metaDir, 'en-US');
    const review = path.join(metaDir, 'review_information');
    console.log(`App: ${app.attributes.name} (${app.id})`);

    // The version being prepared (created first, so App Store Connect opens a new editable app info with it).
    const builds = (await latestBuilds(app.id)).filter((b) => b.state === 'VALID' && !b.expired);
    const build = builds[0];
    const version = await editableOrNewVersion(app.id, build?.version);

    // App info: name, subtitle, privacy policy URL, categories. Locked while only a live version exists.
    try {
    const infos = await all(`/apps/${app.id}/appInfos`);
    const live = ['READY_FOR_DISTRIBUTION', 'READY_FOR_SALE'];
    const info = infos.find((i) => !live.includes(i.attributes.state || i.attributes.appStoreState)) || infos[0];
    const infoLoc = await enUS(`/appInfos/${info.id}/appInfoLocalizations`);
    await api('PATCH', `/appInfoLocalizations/${infoLoc.id}`, {
      data: {
        type: 'appInfoLocalizations',
        id: infoLoc.id,
        attributes: defined({ name: read(en, 'name.txt'), subtitle: read(en, 'subtitle.txt'), privacyPolicyUrl: read(en, 'privacy_url.txt') }),
      },
    });
    console.log('App info: name, subtitle, privacy policy URL set');
    const primary = read(metaDir, 'primary_category.txt');
    const secondary = read(metaDir, 'secondary_category.txt');
    if (primary) {
      const relationships = { primaryCategory: { data: { type: 'appCategories', id: primary } } };
      if (secondary) relationships.secondaryCategory = { data: { type: 'appCategories', id: secondary } };
      await api('PATCH', `/appInfos/${info.id}`, { data: { type: 'appInfos', id: info.id, relationships } });
      console.log(`Categories: ${primary}${secondary ? `, ${secondary}` : ''}`);
    }
    } catch (e) {
      if (e.status !== 409) throw e;
      console.log('App info is locked in its current state; name, subtitle, privacy URL and categories left as they are');
    }
    await api('PATCH', `/appStoreVersions/${version.id}`, {
      data: {
        type: 'appStoreVersions',
        id: version.id,
        attributes: defined({ versionString: build?.version, copyright: read(metaDir, 'copyright.txt') }),
      },
    });
    console.log(`Version: ${build?.version || version.attributes.versionString}, copyright set`);
    const verLoc = await enUS(`/appStoreVersions/${version.id}/appStoreVersionLocalizations`);
    await api('PATCH', `/appStoreVersionLocalizations/${verLoc.id}`, {
      data: {
        type: 'appStoreVersionLocalizations',
        id: verLoc.id,
        attributes: defined({
          description: read(en, 'description.txt'),
          keywords: read(en, 'keywords.txt'),
          promotionalText: read(en, 'promotional_text.txt'),
          supportUrl: read(en, 'support_url.txt'),
          marketingUrl: read(en, 'marketing_url.txt'),
          whatsNew: read(en, 'release_notes.txt'),
        }),
      },
    });
    console.log('Description, keywords, promotional text, support and marketing URLs set');

    // App Review information (no password).
    const reviewAttributes = defined({
      contactFirstName: read(review, 'first_name.txt'),
      contactLastName: read(review, 'last_name.txt'),
      contactPhone: read(review, 'phone_number.txt'),
      contactEmail: read(review, 'email_address.txt'),
      demoAccountName: read(review, 'demo_user.txt'),
      notes: read(review, 'notes.txt'),
    });
    if (reviewAttributes.demoAccountName) reviewAttributes.demoAccountRequired = true;
    let detail = null;
    try {
      detail = (await api('GET', `/appStoreVersions/${version.id}/appStoreReviewDetail`)).data;
    } catch (e) {
      if (e.status !== 404) throw e;
    }
    if (detail) {
      await api('PATCH', `/appStoreReviewDetails/${detail.id}`, {
        data: { type: 'appStoreReviewDetails', id: detail.id, attributes: reviewAttributes },
      });
    } else {
      await api('POST', '/appStoreReviewDetails', {
        data: {
          type: 'appStoreReviewDetails',
          attributes: reviewAttributes,
          relationships: { appStoreVersion: { data: { type: 'appStoreVersions', id: version.id } } },
        },
      });
    }
    console.log('App Review contact, demo account name and notes set (password: Jeff types it in App Store Connect)');

    // Screenshots.
    const pngs = fs.existsSync(shotsDir) ? fs.readdirSync(shotsDir).filter((f) => f.endsWith('.png')).sort() : [];
    const full = (f) => path.join(shotsDir, f);
    console.log('Screenshots:');
    if (PLATFORM === 'MAC_OS') {
      await uploadScreenshots(verLoc.id, 'APP_DESKTOP', pngs.map(full));
    } else {
      await uploadScreenshots(verLoc.id, 'APP_IPHONE_67', pngs.filter((f) => !f.startsWith('ipad-')).map(full));
      await uploadScreenshots(verLoc.id, 'APP_IPAD_PRO_3GEN_129', pngs.filter((f) => f.startsWith('ipad-')).map(full));
    }

    // Build.
    if (build) {
      try {
        await api('PATCH', `/appStoreVersions/${version.id}/relationships/build`, { data: { type: 'builds', id: build.id } });
        console.log(`Build ${build.version} (${build.build}) selected for the version`);
      } catch (e) {
        console.log(`Could not select build ${build.build} yet: ${e.message}`);
      }
    } else {
      console.log('No processed build to select yet');
    }
    console.log('Builds:');
    printBuilds(await latestBuilds(app.id));
    console.log('Nothing was submitted for review.');
    break;
  }
  case 'submit': {
    const app = await findApp(bundleId);
    const version = await editableVersion(app.id);
    const build = (await api('GET', `/appStoreVersions/${version.id}/build`)).data;
    if (!build) throw new Error(`Version ${version.attributes.versionString} has no build selected; run push first`);
    if (build.attributes.processingState !== 'VALID') throw new Error(`Build ${build.attributes.version} is ${build.attributes.processingState}`);
    if (build.attributes.usesNonExemptEncryption === null || build.attributes.usesNonExemptEncryption === undefined) {
      const earlier = (await latestBuilds(app.id, 20)).find((b) => b.id !== build.id && b.encryption !== null && b.encryption !== undefined);
      if (!earlier) throw new Error('Export compliance is not answered on any earlier build; answer it in App Store Connect');
      await api('PATCH', `/builds/${build.id}`, {
        data: { type: 'builds', id: build.id, attributes: { usesNonExemptEncryption: earlier.encryption } },
      });
      console.log(`Export compliance on build ${build.attributes.version}: same answer as build ${earlier.build} (uses non-exempt encryption: ${earlier.encryption})`);
    }
    // After a rejection (or an Invalid Binary) App Store Connect keeps the old submission open as UNRESOLVED_ISSUES
    // and refuses a second one: resubmit that one instead of creating a new submission.
    const open = (await all(`/reviewSubmissions?filter[app]=${app.id}&filter[platform]=${PLATFORM}&limit=50`))
      .find((s) => ['READY_FOR_REVIEW', 'UNRESOLVED_ISSUES'].includes(s.attributes.state));
    const sub = open || (await api('POST', '/reviewSubmissions', {
      data: {
        type: 'reviewSubmissions',
        attributes: { platform: PLATFORM },
        relationships: { app: { data: { type: 'apps', id: app.id } } },
      },
    })).data;
    if (open) console.log(`Reusing open submission ${open.id} (${open.attributes.state})`);
    const items = open ? await all(`/reviewSubmissions/${sub.id}/items?include=appStoreVersion&limit=50`) : [];
    const hasVersion = items.some((i) => i.relationships?.appStoreVersion?.data?.id === version.id);
    if (!hasVersion) {
      await api('POST', '/reviewSubmissionItems', {
        data: {
          type: 'reviewSubmissionItems',
          relationships: {
            reviewSubmission: { data: { type: 'reviewSubmissions', id: sub.id } },
            appStoreVersion: { data: { type: 'appStoreVersions', id: version.id } },
          },
        },
      });
    }
    try {
      await api('PATCH', `/reviewSubmissions/${sub.id}`, {
        data: { type: 'reviewSubmissions', id: sub.id, attributes: { submitted: true } },
      });
    } catch (e) {
      // Seen 2026-12-22: Apple's API refused to resubmit a rejected submission, while the website accepted it.
      if (e.status !== 409 || open?.attributes.state !== 'UNRESOLVED_ISSUES') throw e;
      console.error(e.message);
      console.error(`NOT submitted. The API refused to resubmit the rejected submission ${sub.id}. The version, build and export`);
      console.error('compliance are ready, so finish on the website: App Store Connect > the app > Distribution > the version >');
      console.error(`"Update Review" > "Resubmit to App Review": https://appstoreconnect.apple.com/apps/${app.id}/distribution`);
      process.exit(1);
    }
    console.log(`Version ${version.attributes.versionString} (build ${build.attributes.version}) submitted for App Review (submission ${sub.id})`);
    break;
  }
  default:
    console.error('Usage: node listing.mjs builds|status|push|submit <bundle id> [metadata dir] [screenshots dir]');
    process.exit(2);
}
