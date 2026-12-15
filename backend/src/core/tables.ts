import type { KeySchema, Table } from '../ports/table.js';
import type {
  Business, BusinessLink, CollectionRun, EventRecord, Guest, ListingRequest, LogItem, Reservation,
  SourceSite, Submission, ThreadMessage, UserAttributes, Visit,
} from './types.js';

/** テーブル名(TABLE_PREFIX + キー名)と主キー定義。ローカルもDynamoDBもここを参照する。 */
export const TABLE_DEFS = {
  guests: { pk: 'userId' },
  events: { pk: 'eventId' },
  reservations: { pk: 'userId', sk: 'reservationId' },
  visits: { pk: 'userId', sk: 'visitId' },
  submissions: { pk: 'submissionId' },
  businesses: { pk: 'businessId' },
  businessLinks: { pk: 'code' },
  listingRequests: { pk: 'requestId' },
  threadMessages: { pk: 'threadId', sk: 'messageId' },
  attributes: { pk: 'userId' },
  logs: { pk: 'logId' },
  sourceSites: { pk: 'siteId' },
  collectionRuns: { pk: 'runId' },
} as const satisfies Record<string, KeySchema>;

export interface Tables {
  guests: Table<Guest>;
  events: Table<EventRecord>;
  reservations: Table<Reservation>;
  visits: Table<Visit>;
  submissions: Table<Submission>;
  businesses: Table<Business>;
  businessLinks: Table<BusinessLink>;
  listingRequests: Table<ListingRequest>;
  threadMessages: Table<ThreadMessage>;
  attributes: Table<UserAttributes>;
  logs: Table<LogItem>;
  sourceSites: Table<SourceSite>;
  collectionRuns: Table<CollectionRun>;
}

export type TableName = keyof typeof TABLE_DEFS;

/** アダプタが渡す生成関数から全テーブルを組み立てる。 */
export function buildTables(make: <T extends object>(name: TableName, keys: KeySchema) => Table<T>): Tables {
  return {
    guests: make('guests', TABLE_DEFS.guests),
    events: make('events', TABLE_DEFS.events),
    reservations: make('reservations', TABLE_DEFS.reservations),
    visits: make('visits', TABLE_DEFS.visits),
    submissions: make('submissions', TABLE_DEFS.submissions),
    businesses: make('businesses', TABLE_DEFS.businesses),
    businessLinks: make('businessLinks', TABLE_DEFS.businessLinks),
    listingRequests: make('listingRequests', TABLE_DEFS.listingRequests),
    threadMessages: make('threadMessages', TABLE_DEFS.threadMessages),
    attributes: make('attributes', TABLE_DEFS.attributes),
    logs: make('logs', TABLE_DEFS.logs),
    sourceSites: make('sourceSites', TABLE_DEFS.sourceSites),
    collectionRuns: make('collectionRuns', TABLE_DEFS.collectionRuns),
  };
}
