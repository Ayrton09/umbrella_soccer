// Persistent ranking.
//
// Stats are kept in memory per player and written to the database at every
// round start, at the end of a match, on disconnect and on map end. Play during
// a match goes to the match ranking; play outside one goes to the public
// ranking, which can be turned off. SQLite (a local file, nothing to set up) is
// the default; MySQL uses a section of configs/databases.cfg.
//
// Points earned in goal are ranked apart from points earned playing. "points"
// is the total of both, as it always was, and "gk_points" the part earned in
// goal, so points from before the split count as playing and an older plugin can
// still use the same table.

#define RANK_SCOPE_PUBLIC 0
#define RANK_SCOPE_MATCH 1
#define RANK_SCOPES 2

#define RANK_STAT_POINTS 0
#define RANK_STAT_GOALS 1
#define RANK_STAT_ASSISTS 2
#define RANK_STAT_OWN_GOALS 3
#define RANK_STAT_HITS 4
#define RANK_STAT_PASSES 5
#define RANK_STAT_INTERCEPTIONS 6
#define RANK_STAT_BALL_LOSSES 7
#define RANK_STAT_SAVES 8
#define RANK_STAT_ROUNDS_WON 9
#define RANK_STAT_ROUNDS_LOST 10
#define RANK_STAT_MATCHES 11
#define RANK_STAT_MVPS 12
#define RANK_STAT_GK_POINTS 13
#define RANK_STAT_CLEAN_SHEETS 14
#define RANK_STAT_WINS 15
#define RANK_STAT_COUNT 16
// Columns from here on were added after the first release of the table.
#define RANK_STAT_FIRST_ADDED RANK_STAT_GK_POINTS

#define RANK_TOP_PLAYERS 0
#define RANK_TOP_KEEPERS 1
#define RANK_TOP_GOALS 2
#define RANK_TOP_ASSISTS 3
#define RANK_TOP_SAVES 4
#define RANK_TOP_CLEAN_SHEETS 5
#define RANK_TOP_MVPS 6
#define RANK_TOP_WINS 7
#define RANK_TOP_COUNT 8
// The tops from here on only exist in the match ranking.
#define RANK_TOP_FIRST_MATCH_ONLY RANK_TOP_CLEAN_SHEETS

#define RANK_TABLE "umbrella_soccer_ranking"
#define RANK_TOP_SIZE 10
// A radio menu holds about 512 bytes, so long names are cut in the tops.
#define RANK_TOP_NAME_LENGTH 22

static const char gRankColumns[RANK_STAT_COUNT][] =
{
	"points",
	"goals",
	"assists",
	"own_goals",
	"hits",
	"passes",
	"interceptions",
	"ball_losses",
	"saves",
	"rounds_won",
	"rounds_lost",
	"matches",
	"mvps",
	"gk_points",
	"clean_sheets",
	"wins"
};

static const char gRankTopPhrases[RANK_TOP_COUNT][] =
{
	"Top_Players",
	"Top_Keepers",
	"Top_Goals",
	"Top_Assists",
	"Top_Saves",
	"Top_CleanSheets",
	"Top_Mvps",
	"Top_Wins"
};

ConVar gCvarRanking;
ConVar gCvarRankingDriver;
ConVar gCvarRankingDatabase;
ConVar gCvarRankingPublic;
ConVar gCvarRankingPointsMvp;

Database gRankDb;
bool gRankIsMySQL;
bool gRankConnecting;
// The table has every column; until then nothing is read or written.
bool gRankReady;

int gRankDelta[MAXPLAYERS + 1][RANK_SCOPES][RANK_STAT_COUNT];
bool gRankDirty[MAXPLAYERS + 1];
char gRankAuth[MAXPLAYERS + 1][MAX_AUTH_ID_LENGTH];

// Seconds of the current match, and each player's in goal and playing, on the
// team they are on.
int gRankMatchSeconds;
int gRankKeeperSeconds[MAXPLAYERS + 1];
int gRankFieldSeconds[MAXPLAYERS + 1];
int gRankMatchTeam[MAXPLAYERS + 1];

// The top each player is looking at, to go back to it from a player's card.
int gRankViewScope[MAXPLAYERS + 1];
int gRankViewTop[MAXPLAYERS + 1];

void RankingOnPluginStart()
{
	gCvarRanking = CreateConVar("sm_soccer_ranking", "1", "Keep a persistent player ranking.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	gCvarRankingDriver = CreateConVar("sm_soccer_ranking_driver", "sqlite", "Ranking database: sqlite (local file) or mysql.", FCVAR_NONE);
	gCvarRankingDatabase = CreateConVar("sm_soccer_ranking_database", "umbrella_soccer", "SQLite: file name in data/sqlite. MySQL: section name in configs/databases.cfg.", FCVAR_NONE);
	gCvarRankingPublic = CreateConVar("sm_soccer_ranking_public", "1", "Also rank play outside matches, in a separate public ranking.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	gCvarRankingPointsMvp = CreateConVar("soccer_mod_ranking_points_motm", "50", "Ranking points for the man of the match. Original default: 50.", FCVAR_NOTIFY, true, -100.0, true, 200.0);

	RegConsoleCmd("sm_rank", CmdRank, "Show your soccer ranking.");
	RegConsoleCmd("sm_top", CmdTop, "Show the soccer tops.");
}

// Connects once, after the config has set the driver and database cvars.
void RankingOnConfigsExecuted()
{
	if (!gCvarRanking.BoolValue || gRankDb != null || gRankConnecting)
	{
		return;
	}

	char driver[16];
	char database[64];
	gCvarRankingDriver.GetString(driver, sizeof(driver));
	gCvarRankingDatabase.GetString(database, sizeof(database));
	TrimString(driver);
	TrimString(database);
	if (database[0] == '\0')
	{
		strcopy(database, sizeof(database), "umbrella_soccer");
	}

	if (StrEqual(driver, "mysql", false))
	{
		gRankConnecting = true;
		Database.Connect(OnRankDbConnected, database);
		return;
	}

	char error[255];
	Database db = SQLite_UseDatabase(database, error, sizeof(error));
	if (db == null)
	{
		LogError("Ranking: could not open SQLite database \"%s\": %s", database, error);
		return;
	}
	SetupRankDatabase(db);
}

public void OnRankDbConnected(Database db, const char[] error, any data)
{
	gRankConnecting = false;
	if (db == null)
	{
		LogError("Ranking: could not connect to MySQL: %s", error);
		return;
	}
	SetupRankDatabase(db);
}

void SetupRankDatabase(Database db)
{
	char ident[16];
	db.Driver.GetIdentifier(ident, sizeof(ident));
	gRankIsMySQL = StrEqual(ident, "mysql", false);
	if (gRankIsMySQL)
	{
		db.SetCharset("utf8mb4");
	}
	gRankDb = db;

	char query[1536];
	int length = Format(query, sizeof(query), "CREATE TABLE IF NOT EXISTS %s (steamid VARCHAR(32) NOT NULL, scope INT NOT NULL, name VARCHAR(128) NOT NULL DEFAULT ''", RANK_TABLE);
	for (int stat = 0; stat < RANK_STAT_COUNT; stat++)
	{
		length += Format(query[length], sizeof(query) - length, ", %s INT NOT NULL DEFAULT 0", gRankColumns[stat]);
	}
	Format(query[length], sizeof(query) - length, ", last_seen INT NOT NULL DEFAULT 0, PRIMARY KEY (steamid, scope))%s", gRankIsMySQL ? " DEFAULT CHARSET=utf8mb4" : "");
	gRankDb.Query(OnRankTableCreated, query);
}

public void OnRankTableCreated(Database db, DBResultSet results, const char[] error, any data)
{
	if (results == null)
	{
		FailRankDatabase(error);
		return;
	}
	CheckRankColumn(RANK_STAT_FIRST_ADDED, false);
}

// A table from an older version misses the newer columns. Each one is looked
// for, added if it is not there, and looked for again: another server sharing
// the database may be adding it at the same time.
void CheckRankColumn(int stat, bool added)
{
	if (stat >= RANK_STAT_COUNT)
	{
		gRankReady = true;
		return;
	}

	char query[128];
	Format(query, sizeof(query), "SELECT %s FROM %s LIMIT 1", gRankColumns[stat], RANK_TABLE);
	gRankDb.Query(OnRankColumnChecked, query, added ? -stat : stat);
}

public void OnRankColumnChecked(Database db, DBResultSet results, const char[] error, any data)
{
	int stat = data < 0 ? -data : data;
	if (results != null)
	{
		CheckRankColumn(stat + 1, false);
		return;
	}
	if (data < 0)
	{
		FailRankDatabase(error);
		return;
	}

	char query[160];
	Format(query, sizeof(query), "ALTER TABLE %s ADD COLUMN %s INT NOT NULL DEFAULT 0", RANK_TABLE, gRankColumns[stat]);
	gRankDb.Query(OnRankColumnAdded, query, stat);
}

public void OnRankColumnAdded(Database db, DBResultSet results, const char[] error, any stat)
{
	CheckRankColumn(stat, true);
}

// Nothing stored is touched; the next map tries again.
void FailRankDatabase(const char[] error)
{
	LogError("Ranking: could not set up the table, the ranking is off until the next map: %s", error);
	delete gRankDb;
}

void RankingOnClientPutInServer(int client)
{
	gRankAuth[client][0] = '\0';
	gRankDirty[client] = false;
	gRankKeeperSeconds[client] = 0;
	gRankFieldSeconds[client] = 0;
	gRankMatchTeam[client] = 0;
	for (int scope = 0; scope < RANK_SCOPES; scope++)
	{
		for (int stat = 0; stat < RANK_STAT_COUNT; stat++)
		{
			gRankDelta[client][scope][stat] = 0;
		}
	}
}

void RankingOnClientDisconnect(int client)
{
	RankingFlushClient(client);
	gRankAuth[client][0] = '\0';
}

int GetRankScope()
{
	return gMatchLive ? RANK_SCOPE_MATCH : RANK_SCOPE_PUBLIC;
}

// In goal by choice: standing in for a penalty does not count.
bool IsRankKeeper(int client)
{
	return gPosition[client] == SoccerPosition_Goalkeeper && !gPenaltyStandIn[client];
}

// Points go to the ranking of the position the player has right now.
void RankingAddPoints(int client, int amount)
{
	if (IsValidClient(client))
	{
		RankingAddPointsIn(client, GetRankScope(), amount, IsRankKeeper(client));
	}
}

void RankingAddPointsIn(int client, int scope, int amount, bool keeper)
{
	RankingAddStatIn(client, scope, RANK_STAT_POINTS, amount);
	if (keeper)
	{
		RankingAddStatIn(client, scope, RANK_STAT_GK_POINTS, amount);
	}
}

void RankingAddStat(int client, int stat, int amount)
{
	RankingAddStatIn(client, GetRankScope(), stat, amount);
}

void RankingAddStatIn(int client, int scope, int stat, int amount)
{
	if (!gCvarRanking.BoolValue || amount == 0 || !IsValidClient(client) || IsFakeClient(client))
	{
		return;
	}

	if (scope == RANK_SCOPE_PUBLIC && !gCvarRankingPublic.BoolValue)
	{
		return;
	}

	if (gRankAuth[client][0] == '\0'
		&& !GetClientAuthId(client, AuthId_Steam2, gRankAuth[client], sizeof(gRankAuth[]), true))
	{
		gRankAuth[client][0] = '\0';
		return;
	}

	gRankDelta[client][scope][stat] += amount;
	gRankDirty[client] = true;
}

void RankingFlushAll()
{
	for (int client = 1; client <= MaxClients; client++)
	{
		RankingFlushClient(client);
	}
}

// Writes the pending stats of one player as an upsert per ranking scope. Stats
// stay in memory while there is no connection yet.
void RankingFlushClient(int client)
{
	if (!gRankDirty[client] || !gRankReady || gRankAuth[client][0] == '\0' || !IsClientConnected(client))
	{
		return;
	}

	char name[MAX_NAME_LENGTH];
	GetClientName(client, name, sizeof(name));
	char escapedName[MAX_NAME_LENGTH * 2 + 1];
	char escapedAuth[MAX_AUTH_ID_LENGTH * 2 + 1];
	gRankDb.Escape(name, escapedName, sizeof(escapedName));
	gRankDb.Escape(gRankAuth[client], escapedAuth, sizeof(escapedAuth));

	Transaction txn = new Transaction();
	int queries;
	char query[1536];
	for (int scope = 0; scope < RANK_SCOPES; scope++)
	{
		bool changed;
		for (int stat = 0; stat < RANK_STAT_COUNT; stat++)
		{
			if (gRankDelta[client][scope][stat] != 0)
			{
				changed = true;
				break;
			}
		}
		if (!changed)
		{
			continue;
		}

		Format(query, sizeof(query), "%s INTO %s (steamid, scope, name) VALUES ('%s', %d, '%s')",
			gRankIsMySQL ? "INSERT IGNORE" : "INSERT OR IGNORE", RANK_TABLE, escapedAuth, scope, escapedName);
		txn.AddQuery(query);

		int length = Format(query, sizeof(query), "UPDATE %s SET name = '%s', last_seen = %d", RANK_TABLE, escapedName, GetTime());
		for (int stat = 0; stat < RANK_STAT_COUNT; stat++)
		{
			if (gRankDelta[client][scope][stat] != 0)
			{
				length += Format(query[length], sizeof(query) - length, ", %s = %s + %d",
					gRankColumns[stat], gRankColumns[stat], gRankDelta[client][scope][stat]);
				gRankDelta[client][scope][stat] = 0;
			}
		}
		Format(query[length], sizeof(query) - length, " WHERE steamid = '%s' AND scope = %d", escapedAuth, scope);
		txn.AddQuery(query);
		queries += 2;
	}

	gRankDirty[client] = false;
	if (queries == 0)
	{
		delete txn;
		return;
	}
	gRankDb.Execute(txn, _, OnRankTxnFailed);
}

public void OnRankTxnFailed(Database db, any data, int numQueries, const char[] error, int failIndex, any[] queryData)
{
	LogError("Ranking: saving stats failed at query %d: %s", failIndex, error);
}

void RankingOnMatchStarted()
{
	gRankMatchSeconds = 0;
	for (int client = 1; client <= MaxClients; client++)
	{
		gRankKeeperSeconds[client] = 0;
		gRankFieldSeconds[client] = 0;
		gRankMatchTeam[client] = 0;
	}
}

// Called every second. Changing sides starts a player's count again.
void RankingOnSecond()
{
	if (!gMatchLive || gPaused || gInBreak || gRestartingPeriod)
	{
		return;
	}

	gRankMatchSeconds++;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsValidClient(client) || GetClientTeam(client) < TEAM_T)
		{
			continue;
		}

		int team = GetClientTeam(client);
		if (gRankMatchTeam[client] != team)
		{
			gRankMatchTeam[client] = team;
			gRankKeeperSeconds[client] = 0;
			gRankFieldSeconds[client] = 0;
		}
		if (IsRankKeeper(client))
		{
			gRankKeeperSeconds[client]++;
		}
		else
		{
			gRankFieldSeconds[client]++;
		}
	}
}

// The position a player held for most of the match.
bool IsRankMatchKeeper(int client)
{
	if (gRankKeeperSeconds[client] == 0 && gRankFieldSeconds[client] == 0)
	{
		return IsRankKeeper(client);
	}
	return gRankKeeperSeconds[client] > gRankFieldSeconds[client];
}

// Match end: everyone on a team played the match, the winners won it, a
// goalkeeper who conceded nothing kept a clean sheet and the MVP gets the bonus.
void RankingOnMatchFinished(int mvp, int scoreCT, int scoreT)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsValidClient(client) && GetClientTeam(client) >= TEAM_T)
		{
			RankingAddStat(client, RANK_STAT_MATCHES, 1);
			bool isCT = GetClientTeam(client) == TEAM_CT;
			int scored = isCT ? scoreCT : scoreT;
			int conceded = isCT ? scoreT : scoreCT;
			if (scored > conceded)
			{
				RankingAddStat(client, RANK_STAT_WINS, 1);
			}
			if (conceded == 0 && IsRankMatchKeeper(client) && gRankKeeperSeconds[client] * 2 >= gRankMatchSeconds)
			{
				RankingAddStat(client, RANK_STAT_CLEAN_SHEETS, 1);
			}
		}
	}

	if (IsValidClient(mvp))
	{
		RankingAddStat(mvp, RANK_STAT_MVPS, 1);
		RankingAddPointsIn(mvp, GetRankScope(), gCvarRankingPointsMvp.IntValue, IsRankMatchKeeper(mvp));
	}
	RankingFlushAll();
}

public Action CmdRank(int client, int args)
{
	if (IsValidClient(client))
	{
		ShowClientRank(client);
	}
	return Plugin_Handled;
}

public Action CmdTop(int client, int args)
{
	if (IsValidClient(client))
	{
		ShowTopScopeMenu(client);
	}
	return Plugin_Handled;
}

bool CheckRankingAvailable(int client)
{
	if (!gRankReady)
	{
		PrintToChat(client, "%t", "Ranking_Unavailable");
		return false;
	}
	return true;
}

// What a top is ordered by, on the row with the given alias.
void FormatRankValue(int top, const char[] alias, char[] buffer, int maxlen)
{
	int stat;
	switch (top)
	{
		case RANK_TOP_PLAYERS:
		{
			Format(buffer, maxlen, "(%s.%s - %s.%s)", alias, gRankColumns[RANK_STAT_POINTS], alias, gRankColumns[RANK_STAT_GK_POINTS]);
			return;
		}
		case RANK_TOP_KEEPERS: stat = RANK_STAT_GK_POINTS;
		case RANK_TOP_GOALS: stat = RANK_STAT_GOALS;
		case RANK_TOP_ASSISTS: stat = RANK_STAT_ASSISTS;
		case RANK_TOP_SAVES: stat = RANK_STAT_SAVES;
		case RANK_TOP_CLEAN_SHEETS: stat = RANK_STAT_CLEAN_SHEETS;
		case RANK_TOP_MVPS: stat = RANK_STAT_MVPS;
		default: stat = RANK_STAT_WINS;
	}
	Format(buffer, maxlen, "%s.%s", alias, gRankColumns[stat]);
}

// The place of row "r" in a top. It must order like the top itself does: the
// value, then all the points, then the SteamID.
void FormatRankPlace(int top, char[] buffer, int maxlen)
{
	char mine[48];
	char other[48];
	FormatRankValue(top, "r", mine, sizeof(mine));
	FormatRankValue(top, "b", other, sizeof(other));
	Format(buffer, maxlen,
		"(SELECT COUNT(*) FROM %s b WHERE b.scope = r.scope AND %s > 0 AND (%s > %s OR (%s = %s "
		... "AND (b.points > r.points OR (b.points = r.points AND b.steamid < r.steamid))))) + 1",
		RANK_TABLE, other, other, mine, other, mine);
}

void FormatRankTotal(int top, char[] buffer, int maxlen)
{
	char value[48];
	FormatRankValue(top, "b", value, sizeof(value));
	Format(buffer, maxlen, "(SELECT COUNT(*) FROM %s b WHERE b.scope = r.scope AND %s > 0)", RANK_TABLE, value);
}

// Everything about one player in one ranking: the name, every stat in order,
// and the place and total in the two points tops.
void QueryRankCard(SQLQueryCallback callback, int client, const char[] auth, int scope)
{
	char escapedAuth[MAX_AUTH_ID_LENGTH * 2 + 1];
	gRankDb.Escape(auth, escapedAuth, sizeof(escapedAuth));

	char query[2560];
	int length = Format(query, sizeof(query), "SELECT r.name");
	for (int stat = 0; stat < RANK_STAT_COUNT; stat++)
	{
		length += Format(query[length], sizeof(query) - length, ", r.%s", gRankColumns[stat]);
	}
	for (int top = RANK_TOP_PLAYERS; top <= RANK_TOP_KEEPERS; top++)
	{
		char place[512];
		char total[192];
		FormatRankPlace(top, place, sizeof(place));
		FormatRankTotal(top, total, sizeof(total));
		length += Format(query[length], sizeof(query) - length, ", %s, %s", place, total);
	}
	Format(query[length], sizeof(query) - length, " FROM %s r WHERE r.steamid = '%s' AND r.scope = %d", RANK_TABLE, escapedAuth, scope);

	DataPack pack = new DataPack();
	pack.WriteCell(GetClientUserId(client));
	pack.WriteCell(scope);
	gRankDb.Query(callback, query, pack);
}

// Reads the client and scope back from a query's pack. Returns 0 when the query
// failed or the player left.
int ReadRankQueryPack(DBResultSet results, const char[] error, DataPack pack, int &scope)
{
	pack.Reset();
	int client = GetClientOfUserId(pack.ReadCell());
	scope = pack.ReadCell();
	delete pack;
	if (results == null)
	{
		LogError("Ranking query failed: %s", error);
		return 0;
	}
	return IsValidClient(client) ? client : 0;
}

int FetchRankStat(DBResultSet results, int stat)
{
	return results.FetchInt(1 + stat);
}

// Points, place and total of a card's row in one of the two points tops.
int FetchRankPoints(DBResultSet results, int top, int &place, int &total)
{
	place = results.FetchInt(1 + RANK_STAT_COUNT + top * 2);
	total = results.FetchInt(2 + RANK_STAT_COUNT + top * 2);
	int keeper = FetchRankStat(results, RANK_STAT_GK_POINTS);
	return top == RANK_TOP_KEEPERS ? keeper : FetchRankStat(results, RANK_STAT_POINTS) - keeper;
}

void ShowClientRank(int client)
{
	if (!CheckRankingAvailable(client))
	{
		return;
	}

	char auth[MAX_AUTH_ID_LENGTH];
	if (!GetClientAuthId(client, AuthId_Steam2, auth, sizeof(auth), true))
	{
		PrintToChat(client, "%t", "Ranking_Unavailable");
		return;
	}

	// Queries run in order on the connection, so this flush is counted below.
	RankingFlushClient(client);
	for (int scope = RANK_SCOPE_MATCH; scope >= RANK_SCOPE_PUBLIC; scope--)
	{
		QueryRankCard(OnRankRowLoaded, client, auth, scope);
	}
}

public void OnRankRowLoaded(Database db, DBResultSet results, const char[] error, DataPack pack)
{
	int scope;
	int client = ReadRankQueryPack(results, error, pack, scope);
	if (client == 0)
	{
		return;
	}

	char scopeName[32];
	FormatRankScopeName(client, scope, scopeName, sizeof(scopeName));
	if (!results.FetchRow())
	{
		PrintToChat(client, "%t", "Ranking_NoData", scopeName);
		return;
	}

	for (int top = RANK_TOP_PLAYERS; top <= RANK_TOP_KEEPERS; top++)
	{
		int place;
		int total;
		int points = FetchRankPoints(results, top, place, total);
		if (points > 0)
		{
			PrintToChat(client, "%t", top == RANK_TOP_KEEPERS ? "Ranking_Line_Keeper" : "Ranking_Line_Player", scopeName, place, total, points);
		}
	}
	PrintToChat(client, "%t", "Ranking_Line_Stats", scopeName, FetchRankStat(results, RANK_STAT_GOALS),
		FetchRankStat(results, RANK_STAT_ASSISTS), FetchRankStat(results, RANK_STAT_SAVES));
}

void FormatRankScopeName(int client, int scope, char[] buffer, int maxlen)
{
	Format(buffer, maxlen, "%T", scope == RANK_SCOPE_MATCH ? "Ranking_Scope_Match" : "Ranking_Scope_Public", client);
}

void ShowTopScopeMenu(int client)
{
	Menu menu = new Menu(MenuHandlerTopScope);
	char title[64];
	Format(title, sizeof(title), "%T", "Menu_Top_Choose", client);
	menu.SetTitle(title);
	AddMenuItemPhrase(menu, client, "1", "Ranking_Scope_Match");
	AddMenuItemPhrase(menu, client, "0", "Ranking_Scope_Public");
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandlerTopScope(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
		return 0;
	}

	if (action == MenuAction_Select && IsValidClient(client))
	{
		char info[4];
		menu.GetItem(item, info, sizeof(info));
		ShowTopCategoryMenu(client, StringToInt(info) == RANK_SCOPE_MATCH ? RANK_SCOPE_MATCH : RANK_SCOPE_PUBLIC);
	}
	return 0;
}

void ShowTopCategoryMenu(int client, int scope)
{
	gRankViewScope[client] = scope;
	char scopeName[32];
	FormatRankScopeName(client, scope, scopeName, sizeof(scopeName));
	Menu menu = new Menu(MenuHandlerTopCategory);
	char title[96];
	Format(title, sizeof(title), "%T", "Menu_Top_Title", client, scopeName);
	menu.SetTitle(title);
	int count = scope == RANK_SCOPE_MATCH ? RANK_TOP_COUNT : RANK_TOP_FIRST_MATCH_ONLY;
	for (int top = 0; top < count; top++)
	{
		char info[4];
		IntToString(top, info, sizeof(info));
		AddMenuItemPhrase(menu, client, info, gRankTopPhrases[top]);
	}
	menu.ExitBackButton = true;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandlerTopCategory(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
		return 0;
	}

	if (!IsValidClient(client))
	{
		return 0;
	}

	if (action == MenuAction_Cancel && item == MenuCancel_ExitBack)
	{
		ShowTopScopeMenu(client);
	}
	else if (action == MenuAction_Select)
	{
		char info[4];
		menu.GetItem(item, info, sizeof(info));
		QueryTop(client, gRankViewScope[client], StringToInt(info));
	}
	return 0;
}

// First the viewer's own place, then the top.
void QueryTop(int client, int scope, int top)
{
	if (!CheckRankingAvailable(client))
	{
		return;
	}

	RankingFlushClient(client);
	gRankViewScope[client] = scope;
	gRankViewTop[client] = top;
	char auth[MAX_AUTH_ID_LENGTH];
	char escapedAuth[MAX_AUTH_ID_LENGTH * 2 + 1];
	if (GetClientAuthId(client, AuthId_Steam2, auth, sizeof(auth), true))
	{
		gRankDb.Escape(auth, escapedAuth, sizeof(escapedAuth));
	}

	char value[48];
	char place[512];
	FormatRankValue(top, "r", value, sizeof(value));
	FormatRankPlace(top, place, sizeof(place));
	char query[1024];
	Format(query, sizeof(query), "SELECT %s, %s FROM %s r WHERE r.steamid = '%s' AND r.scope = %d", value, place, RANK_TABLE, escapedAuth, scope);
	DataPack pack = new DataPack();
	pack.WriteCell(GetClientUserId(client));
	pack.WriteCell(scope);
	pack.WriteCell(top);
	gRankDb.Query(OnRankOwnPlaceLoaded, query, pack);
}

public void OnRankOwnPlaceLoaded(Database db, DBResultSet results, const char[] error, DataPack pack)
{
	pack.Reset();
	int userid = pack.ReadCell();
	int scope = pack.ReadCell();
	int top = pack.ReadCell();
	delete pack;
	if (results == null)
	{
		LogError("Ranking query failed: %s", error);
		return;
	}
	if (GetClientOfUserId(userid) == 0 || !gRankReady)
	{
		return;
	}

	int value;
	int place;
	if (results.FetchRow())
	{
		value = results.FetchInt(0);
		place = results.FetchInt(1);
	}

	char expression[48];
	FormatRankValue(top, "r", expression, sizeof(expression));
	char query[512];
	Format(query, sizeof(query),
		"SELECT r.steamid, r.name, %s, r.matches FROM %s r WHERE r.scope = %d AND %s > 0 ORDER BY %s DESC, r.points DESC, r.steamid ASC LIMIT %d",
		expression, RANK_TABLE, scope, expression, expression, RANK_TOP_SIZE);
	DataPack next = new DataPack();
	next.WriteCell(userid);
	next.WriteCell(scope);
	next.WriteCell(top);
	next.WriteCell(value);
	next.WriteCell(place);
	gRankDb.Query(OnRankTopLoaded, query, next);
}

public void OnRankTopLoaded(Database db, DBResultSet results, const char[] error, DataPack pack)
{
	pack.Reset();
	int client = GetClientOfUserId(pack.ReadCell());
	int scope = pack.ReadCell();
	int top = pack.ReadCell();
	int ownValue = pack.ReadCell();
	int ownPlace = pack.ReadCell();
	delete pack;

	if (results == null)
	{
		LogError("Ranking query failed: %s", error);
		return;
	}
	if (!IsValidClient(client))
	{
		return;
	}

	char scopeName[32];
	FormatRankScopeName(client, scope, scopeName, sizeof(scopeName));
	if (results.RowCount == 0)
	{
		PrintToChat(client, "%t", "Ranking_NoData", scopeName);
		ShowTopCategoryMenu(client, scope);
		return;
	}

	Menu menu = new Menu(MenuHandlerTopList);
	char title[192];
	Format(title, sizeof(title), "%T - %s", gRankTopPhrases[top], client, scopeName);
	if (ownValue > 0 && ownPlace > RANK_TOP_SIZE)
	{
		Format(title, sizeof(title), "%s\n%T", title, "Menu_Top_You", client, ownPlace, ownValue);
	}
	menu.SetTitle(title);

	int position;
	while (results.FetchRow())
	{
		position++;
		char auth[MAX_AUTH_ID_LENGTH];
		char name[RANK_TOP_NAME_LENGTH];
		results.FetchString(0, auth, sizeof(auth));
		results.FetchString(1, name, sizeof(name));
		int value = results.FetchInt(2);
		int matches = results.FetchInt(3);
		char line[192];
		if ((top == RANK_TOP_GOALS || top == RANK_TOP_ASSISTS) && scope == RANK_SCOPE_MATCH && matches > 0)
		{
			char average[16];
			Format(average, sizeof(average), "%.1f", float(value) / float(matches));
			Format(line, sizeof(line), "%T", "Menu_Top_Line_Average", client, position, name, value, average);
		}
		else
		{
			Format(line, sizeof(line), "#%d %s - %d", position, name, value);
		}
		menu.AddItem(auth, line);
	}
	menu.ExitBackButton = true;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandlerTopList(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
		return 0;
	}

	if (!IsValidClient(client))
	{
		return 0;
	}

	if (action == MenuAction_Cancel && item == MenuCancel_ExitBack)
	{
		ShowTopCategoryMenu(client, gRankViewScope[client]);
	}
	else if (action == MenuAction_Select && CheckRankingAvailable(client))
	{
		char auth[MAX_AUTH_ID_LENGTH];
		menu.GetItem(item, auth, sizeof(auth));
		QueryRankCard(OnRankCardLoaded, client, auth, gRankViewScope[client]);
	}
	return 0;
}

public void OnRankCardLoaded(Database db, DBResultSet results, const char[] error, DataPack pack)
{
	int scope;
	int client = ReadRankQueryPack(results, error, pack, scope);
	if (client == 0 || !results.FetchRow())
	{
		return;
	}

	char text[MAX_NAME_LENGTH + 40];
	char name[MAX_NAME_LENGTH];
	char scopeName[32];
	results.FetchString(0, name, sizeof(name));
	FormatRankScopeName(client, scope, scopeName, sizeof(scopeName));
	Format(text, sizeof(text), "%s - %s", name, scopeName);
	Panel panel = new Panel();
	panel.SetTitle(text);
	panel.DrawText(" ");
	for (int top = RANK_TOP_PLAYERS; top <= RANK_TOP_KEEPERS; top++)
	{
		int place;
		int total;
		int points = FetchRankPoints(results, top, place, total);
		if (points > 0)
		{
			Format(text, sizeof(text), "%T", top == RANK_TOP_KEEPERS ? "Rank_Card_Keeper" : "Rank_Card_Player", client, place, total, points);
			panel.DrawText(text);
		}
	}
	if (scope == RANK_SCOPE_MATCH)
	{
		DrawRankCardLine(panel, client, "Rank_Card_Matches", results, RANK_STAT_MATCHES, RANK_STAT_WINS);
	}
	DrawRankCardLine(panel, client, "Rank_Card_Goals", results, RANK_STAT_GOALS, RANK_STAT_ASSISTS);
	if (scope == RANK_SCOPE_MATCH)
	{
		DrawRankCardLine(panel, client, "Rank_Card_Saves", results, RANK_STAT_SAVES, RANK_STAT_CLEAN_SHEETS);
		DrawRankCardLine(panel, client, "Rank_Card_Mvps", results, RANK_STAT_MVPS, RANK_STAT_OWN_GOALS);
	}
	else
	{
		DrawRankCardLine(panel, client, "Rank_Card_Saves_Public", results, RANK_STAT_SAVES, RANK_STAT_OWN_GOALS);
	}

	panel.DrawText(" ");
	panel.CurrentKey = 8;
	Format(text, sizeof(text), "%T", "Rank_Card_Back", client);
	panel.DrawItem(text);
	panel.CurrentKey = 10;
	Format(text, sizeof(text), "%T", "Rank_Card_Close", client);
	panel.DrawItem(text);
	panel.Send(client, PanelHandlerRankCard, MENU_TIME_FOREVER);
	delete panel;
}

void DrawRankCardLine(Panel panel, int client, const char[] phrase, DBResultSet results, int first, int second)
{
	char text[128];
	Format(text, sizeof(text), "%T", phrase, client, FetchRankStat(results, first), FetchRankStat(results, second));
	panel.DrawText(text);
}

public int PanelHandlerRankCard(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_Select && item == 8 && IsValidClient(client))
	{
		QueryTop(client, gRankViewScope[client], gRankViewTop[client]);
	}
	return 0;
}
