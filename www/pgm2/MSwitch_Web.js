/**
 * MSwitch_Web.js
 * JavaScript-Zusatzdatei für die MSwitch-Detailansicht in FHEMWEB.
 * Autor: Byte09
 *
 * Abhängigkeiten: MSwitch-Perl-Modul, FHEMWEB und jQuery.
 * Sprachtexte werden zentral vom Perl-Modul bereitgestellt.
 * Bestehende Funktionsnamen, Schnittstellen und Befehlsformate bleiben
 * aus Gründen der Kompatibilität unverändert.
 */

// >>> MSW_UI_I18N BEGIN: Sprachschnittstelle zum MSwitch-Perl-Modul.
// Das Perl-Modul lädt die externen Sprachdateien und stellt die Texte für
// JavaScript bereit. Fehlende Schlüssel bleiben sichtbar.
function MSwitch_UI_Text(key) {
    var table = window.MSwitch_UI_Texts;
    return table && Object.prototype.hasOwnProperty.call(table, key) ? table[key] : "[" + key + "]";
}

function MSwitch_UI_TextAttr(key) {
    return MSwitch_UI_Text(key)
        .replace(/&/g, "&amp;")
        .replace(/"/g, "&quot;")
        .replace(/'/g, "&#39;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;");
}
// <<< MSW_UI_I18N END

// -----------------------------------------------------------------------------
// Vom Perl-Modul bereitgestellte Variablen (historische Referenz):
// -----------------------------------------------------------------------------

var version = '8.0.20';
var info = '';
var debug = 'off';
var datatarget = 'undef';

//var innerset = $( "div[cmd='set']" ).html();
// -----------------------------------------------------------------------------
var checkfield = '';
// Ursprünglichen HTML-Code für nicht verfügbare Einträge sichern (historische Referenz).
// var ORGdistricode = $( "#Distributor" ).html();

var globaldetails2 = 'start';
var globallock = '';
var t = $("#MSwitchWebTR"), ip = $(t).attr("ip"), ts = $(t).attr("ts");
FW_replaceWidget("[name=aw_ts]", "aw_ts", ["time"], "12:00");
$("[name=aw_ts] input[type=text]").attr("id", "aw_ts");

var randomdev = [];
var target = document.querySelector('div[informid="' + devicename + '-Debug"]'); // Debug-Log
var config = { attributes: true, childList: true, characterData: true }; // Debug-Log

$(function () {
    $("<p style='text-align: left;' name='sethelp'>" + MSwitch_UI_Text("js_help") + "</p>").appendTo("div[cmd='get']");
    $("[name=sethelp]").css("display", "none");

    $("<p style='text-align: left;' name='attrhelp'>" + MSwitch_UI_Text("js_help") + "</p>").appendTo("div[cmd='attr']");
    $("[name=attrhelp]").css("display", "none");
});

// Alle Hilfeabrufe verwenden die vorhandene lesende FHEMWEB-API und CSRF.
// Erfolgreiche Antworten sowie laufende Abrufe je Thema im Seiten-RAM halten.
var mswHelpCache = new Map(), mswNativeHelpTicket = 0, mswHelpDialogTicket = 0;
function MSwitch_Help_Text(key,fallback) {
    var value = MSwitch_UI_Text(key);
    return !value || value === '['+key+']' ? fallback : value;
}
function MSwitch_Help_Request(kind,key) {
    key = key || '';
    var root = document.getElementById('msw-modern-root');
    var language = root && root.getAttribute('data-language');
    var cacheKey = JSON.stringify([devicename,language,kind,key]);
    if (mswHelpCache.has(cacheKey)) return mswHelpCache.get(cacheKey);
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','get '+devicename+' uiHelp '+kind+(key ? ' '+key : ''));
    url.searchParams.set('XHR','1');
    var controller = typeof AbortController !== 'undefined' ? new AbortController() : null;
    var timeout = controller ? setTimeout(function () {controller.abort();},15000) : null;
    var options = {credentials:'same-origin',cache:'no-store'};
    if (controller) options.signal = controller.signal;
    var promise = window.MSwitchTransport.request(url.href,options).then(function (response) {
        if (!response.ok) throw new Error('HTTP '+response.status);
        return response.json();
    }).then(function (result) {
        if (!result || result.device !== devicename || result.kind !== kind || result.key !== key ||
            (language && String(result.language).toLowerCase() !== language.toLowerCase()) ||
            typeof result.text !== 'string' || (result.found !== '0' && result.found !== '1'))
            throw new Error('Invalid help response');
        return result.found === '1' ? result.text : null;
    }).catch(function (error) {
        mswHelpCache.delete(cacheKey); // Fehler werden beim naechsten Klick erneut versucht.
        throw error;
    }).finally(function () {if (timeout) clearTimeout(timeout);});
    mswHelpCache.set(cacheKey,promise);
    return promise;
}
function MSwitch_Help_Inline(raw) {
    // Technische Platzhalter wortwoertlich, nur bekannte Format-Tags zulassen.
    return String(raw).split(/\r?\n/).map(MSwitch_Modern_HelpInline).join('<br>');
}
function MSwitch_Help_Native(kind,select) {
    if(window.MSwitchDenied?.help)return; // MSW_RELEASE_TEMP
    if (HELPMODE == '0') return;
    var key = select.value, ticket = ++mswNativeHelpTicket;
    var target = $(kind === 'attr' ? '[name=attrhelp]' : '[name=sethelp]');
    $(kind === 'attr' ? '[name=sethelp]' : '[name=attrhelp]').hide();
    target.show().text(MSwitch_Help_Text('js_help_loading','Loading help…'));
    MSwitch_Help_Request(kind,key).then(function (raw) {
        if (ticket !== mswNativeHelpTicket || select.value !== key) return;
        if (raw === null) target.text(MSwitch_UI_Text('js_help_missing'));
        else target.html(MSwitch_Help_Inline(raw));
    }).catch(function () {
        if (ticket === mswNativeHelpTicket && select.value === key)
            target.text(MSwitch_Help_Text('js_help_failed','Help could not be loaded. Please try again.'));
    });
}
// Delegiert, damit von FHEMWEB erneuerte SET/GET/Attribut-Dropdowns weiter funktionieren.
$(document).off('change.mswNativeHelp','select').on('change.mswNativeHelp','select',function () {
    var kind = ['set','get','attr'].find(function (entry) {return this.id === 'sel_'+entry+devicename;},this);
    if (kind) MSwitch_Help_Native(kind,this);
});

// -----------------------------------------------------------------------------
// Initialisierung der MSwitch-Detailansicht
// -----------------------------------------------------------------------------

function teststart() {
    const logArea=document.querySelector('textarea[id="log"][name="log"]');
    if(logArea) {
        MSwitch_logBuffer(logArea);
        MSwitch_logFilter(logArea);
    }
    // Startfunktionen der Detailansicht ausführen.

    const shortarray1 = ['.Device_Affected_Details_new', '.sysconf', '.AttrList', '.Trigger_condition', '.Device_Events'];

    for (const element of shortarray1) {
        //alert(element);

        if ($('div[informid="' + devicename + '-' + element + '"]').length > 0) {
            var disp = $('div[informid="' + devicename + '-' + element + '"]').html();
            var res;
            if (disp.length > 35) {
                res = disp.substring(0, 35);
                $('div[informid="' + devicename + '-' + element + '"]').html(res + MSwitch_UI_Text("js_truncated"));
            }
            /* else
            {
                res = disp;
                $('div[informid="'+devicename+'-'+element+'"]').html(res);
            } */

        }
    }

    if ($('#disp').length > 0) {
        var disp = $('#disp').html();
        var res;
        if (disp.length > 15) {
            res = disp.substring(0, 15);
        }
        $('#disp').html(res + MSwitch_UI_Text("js_truncated"));
    }

    // Eventmonitor initialisieren.
    $("#log2").text("");
    $("#log1").text("");
    $("#log3").text("");
    //var field = $('<br><select style="width: 30em;" size="5" id ="lf" multiple="multiple" name="lf" size="6"  onclick="javascript:transferevent()" ></select>');
    //$(field).appendTo('#log2');

    events = new Array;

    // Vorbereitung der Geräteauswahl und Umbenennungsfunktion.
    if (debug == 'on') {
        console.debug(devicename + ' Debug MSwitchweb an')
    };

    ALLDEVICESALIAS.unshift("");

    // Dubletten aus der Gerätetyp-Liste entfernen.
    const ACTIVEMOD = ALLDEVICESTYPE.filter(function (ele, pos) {
        return ALLDEVICESTYPE.indexOf(ele) == pos;
    })
    ACTIVEMOD.unshift(".*");
    var selectElement = document.getElementById('modtype');
    for (var key in ACTIVEMOD) {
        if (ACTIVEMOD[key] == "") {
            continue;
        }
        var option = new Option(ACTIVEMOD[key], ACTIVEMOD[key]);
        selectElement.options[key] = option;
    }

    var selectElement = document.getElementById('affected_third_devices');
    for (var key in ALLDEVICESSELECTED) {
        if (ALLDEVICESSELECTED[key] == "") {
            continue;
        }
        var option = new Option(ALLDEVICESSELECTED[key], ALLDEVICESSELECTED[key]);
        selectElement.options[key] = option;
    }

    var selectElement = document.getElementById('affected_second_devices');
    for (var key in ALLDEVICES) {
        if (ALLDEVICESALIAS[key] != "") {
            var option = new Option(ALLDEVICES[key] + " (a:" + ALLDEVICESALIAS[key] + ")", ALLDEVICES[key]);
        } else {
            var option = new Option(ALLDEVICES[key], ALLDEVICES[key]);
        }

        selectElement.options[key] = option;
    }
    var select = document.getElementById('affected_third_devices');
    var length = select.options.length;
    if (length < 1) {
        $(affected_third_devices).css("width", "175px");
    }

    //alert(DEVICETOTRIGGERSELECT);
    var selectElement = document.getElementById('trigdevnew');
    for (var key in ALLDEVICESTOTRIGGER) {
        if (ALLDEVICESTOTRIGGER[key] == "") {
            continue;
        }
        var option = new Option(ALLDEVICESTOTRIGGERZUSATZ[key], ALLDEVICESTOTRIGGER[key]);
        selectElement.options[key] = option;
        if (ALLDEVICESTOTRIGGER[key] == DEVICETOTRIGGERSELECT) {
            selectElement.options[key].selected = true;
        }
    }

    // Eingabefelder für die Geräteumbenennung bereitstellen.
    if (RENAME == 'on') {
        //alert("RENAME");

        var r1 = $('<input type="button" value="' + RENAMEBUTTON + '" onclick=" javascript: newname() "/>');
        var r2 = $('<input type="button" value="' + RELOADBUTTON + '" onclick=" javascript: reload() \"/>');
        var r3 = $('<input type="text" id = "newname" value="' + devicename + '"/>');
        $(".col1").text("");
        $(r3).appendTo('.col1');
        $(r2).appendTo('.col1');
        $(r1).appendTo('.col1');
    }

    // Nur die geschlossene Variablenhilfe vorbereiten; Werte erst beim Oeffnen.
    varinf = '<details class="msw-vars-help"><summary>' + MSwitch_UI_TextAttr("js_vars") +
        '</summary><div class="msw-vars-grid"></div></details>';
    // Gerätehilfe in FHEMWEB ersetzen.

    $.each($(".detLink"), function (test) {
        var htmlString = $(this).html();
        if (htmlString == '<a href="#">Help for MSwitch</a>') {
            $(this).html('<a href=\"javascript: fullhelp()\">' + MSwitch_UI_Text("js_help_link") + '</a>');
        }
    });

    // &nbsp;<a href=\"javascript: raw()\">Raw definition</a>
    // <a href=\"javascript: reset(\'check\')\">Reset this device ('+devicename+')</a>&nbsp;&nbsp;

    var $el = $("#moreCmds");
    $el.empty();
    // Zusätzliches Befehlsmenü neu aufbauen.
    $el.append($("<option></option>").attr("new-cmd", "...").text("..."));
    $el.append($("<option></option>").attr("new-cmd", "rawDef").attr("value", "Raw definition").text(MSwitch_UI_Text("js_rawdef")));
    $el.append($("<option></option>").attr("new-cmd", "reset").attr("value", "Reset device").text(MSwitch_UI_Text("js_reset")));
    $el.append($("<option></option>").attr("data-cmd", "style iconFor " + devicename).attr("value", "Select icon").text(MSwitch_UI_Text("js_icon")));
    $el.append($("<option></option>").attr("data-cmd", "style showDSI " + devicename).attr("value", "Extend devStateIcon").text(MSwitch_UI_Text("js_dsi")));
    $el.append($("<option></option>").attr("data-cmd", "delete " + devicename).attr("value", "Delete " + devicename).text(MSwitch_UI_Text("js_delete") +
        " " + devicename));

    // Hilfebereich zur Detailansicht hinzufügen.
    r4 = $('<br><div id="helptext">' + MSwitch_UI_Text("js_help_text") + '<\div>');
    $(r4).appendTo("#content");
    $("#helptext").css("display", "none");

    // EXEC1: übergebene Initialisierungsdaten verarbeiten.

    if (EXEC1 == '1') {
        //alert('aus java '+EXEC1);
        if (debug == 'on') {
            console.debug('EXEC1')
        };
        var affected = document.getElementById('affected').value;
        var devices = affected.split(",");
        var i;
        var len = devices.length;
        for (i = 0; i < len; i++) {
            testname = devices[i].split("-");
            if (testname[0] == "FreeCmd") {
                continue;
            }
            sel = devices[i] + '_on';
            sel1 = devices[i] + '_on_sel';
            sel2 = 'cmdonopt' + devices[i] + '1';
            sel3 = 'cmdseton' + devices[i];
            aktcmd = document.getElementById(sel).value;
            aktset = document.getElementById(sel3).value;

            if (debug == 'on1') {
                console.debug('document: ' + document.getElementById(sel).value + '\n sel: ' + sel1 + '\n aktset: ' + aktset +
                    '\n sel12: ' + sel2)
            }

            activate(document.getElementById(sel).value, sel1, aktset, sel2);
            sel = devices[i] + '_off';
            sel1 = devices[i] + '_off_sel';
            sel2 = 'cmdoffopt' + devices[i] + '1';
            sel3 = 'cmdsetoff' + devices[i];
            aktcmd = document.getElementById(sel).value;
            aktset = document.getElementById(sel3).value;

            if (debug == 'on1') {
                console.debug(document.getElementById(sel).value + ' ' + sel1 + ' ' + aktset + ' ' + sel2)
            }

            activate(document.getElementById(sel).value, sel1, aktset, sel2);
        }
    }

    var x = document.getElementsByClassName('randomidclass');
    for (var i = 0; i < x.length; i++) {
        var t = x[i].id;
        randomdev.push(t);
    }

    // -----------------------------------------------------------------------------

    globaldetails2 = 'undefined';

    var x = document.getElementsByClassName('devdetails2');
    for (var i = 0; i < x.length; i++) {
        var t = x[i].id;
        globaldetails2 += document.getElementById(t).value;
    }

    var globaldetails = 'undefined';
    var x = document.getElementsByClassName('devdetails');
    for (var i = 0; i < x.length; i++) {
        var t = x[i].id;
        globaldetails += document.getElementById(t).value;

        document.getElementById(t).onchange = function () {
            var changedetails;
            var y = document.getElementsByClassName('devdetails');
            for (var i = 0; i < y.length; i++) {
                var t = y[i].id;
                changedetails += document.getElementById(t).value;
            }
            if (changedetails != globaldetails) {
                globallock = ' unsaved device actions';
                ["aw_dist1", "aw_dist2", "aw_dist", "aw_trig", "aw_md20", "aw_addevent", "aw_dev"].forEach(lock,);
                randomdev.forEach(lock);
            }
            if (changedetails == globaldetails) {
                ["aw_dist1", "aw_dist2", "aw_dist", "aw_trig", "aw_md20", "aw_addevent", "aw_dev"].forEach(unlock,);
                randomdev.forEach(unlock);
            }
        }
    }

    MSwitch_Trigger_Bind();
    if (MSwitch_EventSave_State(document) === 'on') MSwitch_LiveEventSchedule();

    // Gespeicherten ID-Filter berücksichtigen.
    var cookie = getCookieValue("Mswitch_ids_" + devicename);
    if (cookie == "") {} else {
        document.getElementById('aw_showid1').value = cookie;
        $("[name=noshow]").css("display", "none");
        allids = cookie.split(",");

        for (i = 0; i < allids.length; i++) {
            test = "[idnumber=" + allids[i] + "]";
            $(test).css("display", "block");
        }
    }

    return;
} // Ende der Startfunktionen

// -----------------------------------------------------------------------------
// Eventmonitor und Debug-Ausgabe
// -----------------------------------------------------------------------------

// Den Monitor gezielt an der aktuellen Event-Karte initialisieren.
var mswEventMonitorPaused = false;
function MSwitch_EventMonitor_Set(monitor, previousEvents, paused) {
    if (!monitor) return null;
    var table = monitor.closest('table');
    if (!table) return null;
    var log1 = table.querySelector('#log1'), log2 = table.querySelector('#log2'), log3 = table.querySelector('#log3');
    if (!log1 || !log2 || !log3) return null;
    log1.textContent = '';
    log2.textContent = '';
    log3.textContent = '';
    events = [];
    mswEventMonitorPaused = !!(monitor.checked && paused);
    if (!monitor.checked) return null;
    log1.textContent = MSwitch_UI_Text("js_events_live");
    var pause = document.createElement('button');
    pause.type = 'button';
    pause.className = 'msw-event-pause';
    function updatePauseButton() {
        var label = mswEventMonitorPaused
            ? MSwitch_Trigger_Text('js_eventmonitor_resume','Resume event monitor')
            : MSwitch_Trigger_Text('js_eventmonitor_pause','Pause event monitor');
        pause.textContent = (mswEventMonitorPaused ? '\u25B6 ' : '\u23F8 ') + label;
        pause.setAttribute('aria-pressed',String(mswEventMonitorPaused));
        pause.title = label;
    }
    pause.addEventListener('click',function () {
        mswEventMonitorPaused = !mswEventMonitorPaused;
        updatePauseButton();
    });
    updatePauseButton();
    log1.appendChild(pause);
    var list = document.createElement('select');
    list.id = 'lf';
    list.name = 'lf';
    list.multiple = true;
    list.size = 6;
    list.style.width = '30em';
    list.addEventListener('change',transferevent);
    log2.appendChild(document.createElement('br'));
    log2.appendChild(list);
    var clear = document.createElement('button');
    clear.type = 'button';
    clear.className = 'msw-event-clear';
    clear.textContent = MSwitch_Trigger_Text('js_eventmonitor_clear','Clear window');
    clear.addEventListener('click',function () {
        list.replaceChildren();
        list.mswChars=0;
        log3.textContent='';
        events = [];
    });
    log1.appendChild(clear);
    list.mswNote=log3;
    (previousEvents || []).forEach(function (event) {
        MSwitch_monitorAdd(list,event);
    });
    return list;
}

// Permanenter Eventspeicher: nur serverseitig bestaetigte neue Optionen
// ergaenzen. Monitorpause, Auswahlwerte, Dirty-Baselines und Eventhandler
// bleiben unveraendert. Keine zusaetzliche Speicherung im Browser.
var mswOptionIndex = new WeakMap();
var mswLiveEventTimer = null, mswLiveEventEpoch = 0, mswLiveEventInFlight = false, mswLiveEventRetry = 0;
function MSwitch_LiveEventInvalidate() {
    mswLiveEventEpoch++;
    mswLiveEventRetry = 0;
}
function MSwitch_LiveEventAppend(payload) {
    var root = document.getElementById('msw-modern-root');
    if (!root || payload.device !== devicename || payload.source !== mswTriggerSavedSource ||
        MSwitch_EventSave_State(document) !== 'on' || typeof payload.events !== 'string') return;
    var values = Array.from(new Set(payload.events.split('#[tr]').filter(function(value) {
        return value && value !== 'no_trigger' && value !== 'match_sequenz';
    })));
    if (!values.length) return;
    root.querySelectorAll('select#trigon,select#trigoff,select#trigcmdon,select#trigcmdoff,select#eventtest,select[id^="ideventNR"],select[id^="checkon"],select[id^="checkoff"]').forEach(function(field) {
        var general = !/^(trigon|trigoff|trigcmdon|trigcmdoff)$/.test(field.id);
        var index=mswOptionIndex.get(field);
        if(!index || index.length!==field.options.length || index.first!==field.options[0]){
            index={first:field.options[0],length:field.options.length,values:new Set(Array.from(field.options,function(o){return o.value}))};
            mswOptionIndex.set(field,index);
        }
        var known=index.values;
        var selected = field.selectedIndex;
        values.forEach(function(value) {
            // Entspricht den beiden serverseitigen Optionsvorlagen.
            value = value.replace(/\[bs\]/g,'|');
            if (general) value = value.trimEnd();
            if (!value || known.has(value)) return;
            field.add(new Option(value,value,false,false));
            known.add(value);index.length=field.options.length;index.first=field.options[0];
        });
        // Kein automatisches Waehlen eines neu eingegangenen Events.
        field.selectedIndex = selected;
    });
}
function MSwitch_LiveEventSchedule() {
    if (mswLiveEventTimer !== null) return;
    mswLiveEventTimer = setTimeout(function() {
        mswLiveEventTimer = null;
        if (!document.getElementById('msw-modern-root')) return;
        if (MSwitch_Section_Conflict() || mswLiveEventInFlight) { MSwitch_LiveEventSchedule(); return; }
        if (MSwitch_EventSave_State(document) !== 'on') return;
        var epoch = mswLiveEventEpoch;
        var url = new URL(location.pathname,location.href);
        url.searchParams.set('cmd','get '+devicename+' liveEventChoices');
        url.searchParams.set('XHR','1');
        mswLiveEventInFlight = true;
        window.MSwitchTransport.request(url.href,{credentials:'same-origin',cache:'no-store'}).then(function(response) {
            if (!response.ok) throw new Error('HTTP '+response.status);
            return response.json();
        }).then(function(payload) {
            // Keine alten Optionen nach Loeschen/Triggerwechsel wieder einfuegen.
            if (epoch !== mswLiveEventEpoch || MSwitch_Section_Conflict()) { MSwitch_LiveEventSchedule(); return; }
            if (payload.device !== devicename || payload.state !== 'on' || payload.source !== mswTriggerSavedSource) return;
            MSwitch_LiveEventAppend(payload);
            mswLiveEventRetry = 0;
        }).catch(function() {
            if (++mswLiveEventRetry <= 2) MSwitch_LiveEventSchedule();
            else MSwitch_UI_Feedback('msw-live-events-status',MSwitch_Trigger_Text('js_live_events_failed','Could not update saved event choices.'),'warning',7000);
        }).finally(function() { mswLiveEventInFlight = false; });
    },400);
}
function MSwitch_LiveStoredEvents(payload) {
    if (!payload || payload.device !== devicename || !document.getElementById('msw-modern-root')) return;
    if (MSwitch_Section_Conflict()) {
        // Ein anderer Speichervorgang kann die Selects ersetzen oder die Liste loeschen.
        // Danach nur den aktuellen Serverstand abgleichen, keine alten Deltas wiederholen.
        MSwitch_LiveEventSchedule();
        return;
    }
    MSwitch_LiveEventAppend(payload);
}

// Fügt ein neues, noch nicht angezeigtes Event in den aktiven Eventmonitor ein.
function writeevent(line) {
    var monitor = document.getElementById('eventmonitor');
    if (!monitor || !monitor.checked || mswEventMonitorPaused) return;
    var table = monitor.closest('table');
    if (!table) return;
    var list = table.querySelector('#lf') || MSwitch_EventMonitor_Set(monitor);
    if (!list || typeof events === "undefined" || !Array.isArray(events)) return;
    var encodedline = decodeURIComponent(line);
    MSwitch_monitorAdd(list,encodedline);
}

// Only the transient selection list. Never edit saved trigger choices.
function MSwitch_monitorAdd(list,value) {
    if (!value || events.includes(value)) return;
    function notice(){
        if(list.mswNote && !list.mswNote.textContent)
            list.mswNote.textContent=MSwitch_Trigger_Text('js_monitor_limit','Live list limited to 250 events / 65536 characters.');
    }
    if(value.length>65536){notice();return}
    let size=list.mswChars||0;
    while(events.length>=250 || size+value.length>65536){
        // Preserve the user's current selection for transfer.
        const index=events.findIndex((_,i)=>!list.options[i].selected);
        notice();
        if(index<0)return;
        size-=events.splice(index,1)[0].length;
        list.mswChars=size;
        list.remove(index);
    }
    events.push(value);
    list.mswChars=size+value.length;
    list.add(new Option(value,value));
}

// Bound the queue at receipt, even if a background tab never gets a frame.
// One timer per active log, no polling. Keep complete multiline entries.
function MSwitch_logBuffer(area){
    if(area.mswBuffer)return area.mswBuffer;
    const entries=[];
    let size=0,timer=null,frame=null,limited=area.dataset.mswTail==='1';
    const note=document.createElement('small');
    area.before(note);
    function push(text){
        if(!text)return;
        if(text.length>131072){limited=true;return}
        entries.push({text});size+=text.length+1;
        while(entries.length>500 || size>131073){
            limited=true;size-=entries.shift().text.length+1;
        }
    }
    function sync(){
        if(area.mswTreeOnly)return;
        area.value=entries.map(e=>e.text.replace(/(AUFRUF ENDE [^\n]*)\n+\-{20,}\s*$/,'$1\n────────')).join('\n');
        note.textContent=limited?(window.MSwitch_UI_Texts?.trace_limit||'Live log limited to 500 entries / 131072 characters.'):'';
    }
    function flush(){
        frame=null;
        if(area.isConnected===false||area.mswTreeOnly)return;
        sync();
        if(area.mswFilter && area.dataset.mswDiagnostic!=='1')area.mswFilter.update();
        else if(document.getElementById('autoscroll')?.checked)area.scrollTop=area.scrollHeight;
    }
    function append(text){
        push(text);
        if(timer===null && frame===null)timer=setTimeout(()=>{
            timer=null;frame=requestAnimationFrame(flush);
            if(area.mswTreeOnly)area.dispatchEvent(new Event('msw-log-update'));
        },250);
    }
    function clear(){
        entries.length=0;size=0;limited=false;
        if(timer!==null)clearTimeout(timer);
        if(frame!==null)cancelAnimationFrame(frame);
        timer=frame=null;sync();area.mswFilter?.clear();
        if(area.mswTreeOnly)area.dispatchEvent(new Event('msw-log-update'));
    }
    for(const text of area.value.split(/\n(?=\d{4}-\d\d-\d\d \d\d:\d\d:\d\d \[[\d+]+\] )/))push(text);
    sync();
    return area.mswBuffer={entries,append,clear,sync,resume:flush};
}


// Device log: keep the original textarea for FHEMWEB and the diagnostic report.
// Only parse the structured first line. User commands and continuations stay text.
function MSwitch_logFilter(area) {
    if (!area || area.dataset.mswLevel!=='8' || area.mswFilter) return;
    const words = {
        lastdispatch:'Aktivität',incoming:'Letzter Eingang',checked:'Geprüft',sent:'Übergeben',multiple:'Mehrere Events im Aufruf',unknown:'Ursprung nicht im Log',nodispatch:'Keine Übergabe im Log',
        title:'Logfilter',reset:'Filter zurücksetzen',all:'Alle',none:'Keine Treffer',
        ids:'Zweig-IDs',call:'Aufruf-ID',general:'Zugehörige allgemeine Meldungen',
        search:'Freitext',cmd:'Befehlsweg',condition:'Bedingung',yes:'Erfüllt',no:'Nicht erfüllt',
        type:'Meldung',delay:'Verzögerung',repeat:'Wiederholung',error:'Fehler und Warnungen',
        source:'Auslöser',event:'Event',timer:'Timer',set:'Manuell / SET',
        only:'Nur diese ID',hide:'ID ausblenden',add:'ID hinzufügen',jump:'Zum Zweig',
        follow:'Ablauf verfolgen',exact:'Nur dieser Aufruf',back:'Alle Abläufe',
        close:'Schließen',limit:'Ältere Einträge nur in der Logdatei',empty:'Noch keine Zweig-IDs',
        hint:'Aufruf-ID anklicken, um dem Ablauf einschließlich Verzögerungen und Wiederholungen zu folgen.'
    };
    const t=k=>(window.MSwitch_UI_Texts||{})['trace_'+k] || words[k];
    function el(parent,tag,text) {
        const e=document.createElement(tag);
        if(text!=null)e.textContent=text;
        parent.append(e);
        return e;
    }
    function button(parent,text,fn){
        const b=el(parent,'button',text);
        b.type='button'; b.onclick=fn; return b;
    }
    const box=document.createElement('div');
    box.className='msw-trace';
    area.before(box);
    el(box,'style',`
    .msw-trace{min-width:0;max-width:100%;margin:8px 0;overflow-wrap:anywhere;container:mswtrace / inline-size}
    .msw-trace[hidden],.msw-trace button[hidden]{display:none!important}
    .msw-trace summary{cursor:pointer;font-weight:600;padding:9px 0;color:var(--msw-accent,inherit)}
    .msw-trace details[open] summary{border-bottom:1px solid var(--msw-border,#aaa)}
    .msw-trace .hint{display:block;font-size:.88em;line-height:1.4;margin:8px 0 12px;color:var(--msw-muted,inherit)}
    .msw-trace .incoming:not(:empty){font-size:.9em;padding:6px 0;color:var(--msw-accent,inherit)}
    .msw-trace .chips small.sent{color:var(--msw-accent,inherit)}
    .msw-trace .chips small:empty{display:none}
    .msw-trace .ids-title{font-weight:600;font-size:.92em}
    .msw-trace .controls{display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin:8px 0}
    .msw-trace .controls>*{max-width:100%;min-width:0;box-sizing:border-box}
    .msw-trace .controls button,.msw-trace .fields select,.msw-trace .fields input[type=search]{
        appearance:auto;box-sizing:border-box;min-width:0;max-width:100%;min-height:40px;height:auto;
        border:1px solid var(--msw-border,#aaa);border-radius:6px;box-shadow:none;background:var(--msw-bg,transparent);
        color:var(--msw-ink,inherit);padding:7px 10px;margin:0;font:inherit;line-height:1.35;white-space:normal;overflow-wrap:anywhere}
    .msw-trace .controls button{cursor:pointer}
    .msw-trace .controls button:focus-visible{outline:2px solid var(--msw-accent,LinkText);outline-offset:1px}
    .msw-trace .controls.chips,.msw-trace .controls.fields{display:grid;align-items:stretch;grid-template-columns:minmax(0,1fr)}
    .msw-trace .chips button{width:100%;text-align:left;display:grid;grid-template-columns:4.2em minmax(0,1fr);
        align-items:center;gap:8px;padding:8px 10px;font-size:.94em}
    .msw-trace .chips .idtag{color:var(--msw-accent,LinkText);font-weight:600}
    .msw-trace .chips .target{min-width:0;line-height:1.35}
    .msw-trace .chips small{display:block;font-size:.9em;color:var(--msw-muted,inherit);margin-top:3px}
    .msw-trace .chips button[aria-pressed=true]{background:var(--msw-soft,#ddebd8);border-color:var(--msw-accent,LinkText)}
    .msw-trace .chips button[aria-pressed=true] .idtag:before{content:'✓ '}
    .msw-trace .controls.fields{margin:14px 0 8px;gap:10px}
    .msw-trace .fields label{display:flex;flex-direction:column;gap:4px;justify-content:end;font-size:.9em}
    .msw-trace .fields select,.msw-trace .fields input[type=search]{width:100%;font-size:16px}
    .msw-trace .fields label.general{flex-direction:row-reverse;justify-content:flex-end;align-items:center;grid-column:1/-1;gap:8px;min-height:36px;cursor:pointer}
    .msw-trace .general input{margin:0;flex:0 0 20px;width:20px;height:20px;accent-color:var(--msw-accent,auto)}
    .msw-trace .controls.bar button{flex:1 1 auto}
    .msw-trace .bar small:empty{display:none}
    .msw-trace .menu button{flex:1 1 130px}
    @container mswtrace (min-width:328px){
        .msw-trace .controls.fields{grid-template-columns:repeat(2,minmax(0,1fr))}
    }
    @container mswtrace (min-width:328px) and (max-width:449px){
        .msw-trace .fields label:nth-child(3),.msw-trace .fields label:nth-child(4){grid-column:1/-1}
    }
    @container mswtrace (min-width:620px){
        .msw-trace .controls.chips{grid-template-columns:repeat(2,minmax(0,1fr))}
        .msw-trace .controls.bar button{flex:0 1 auto}
    }
    @container mswtrace (min-width:900px){
        .msw-trace .controls.fields{grid-template-columns:repeat(4,minmax(0,1fr))}
        .msw-trace .fields label.search{grid-column:span 2}
    }
    @container mswtrace (max-width:619px){
        .msw-trace .controls button,.msw-trace .fields select,.msw-trace .fields input[type=search]{min-height:44px}
    }
    .msw-trace .stream .call-end{border-bottom:1px solid var(--msw-border,#aaa);margin-bottom:8px;padding-bottom:8px}
    .msw-trace .stream{width:100%;box-sizing:border-box;height:clamp(230px,40vh,460px);min-height:180px;resize:vertical;overflow:auto;white-space:pre-wrap;overflow-wrap:anywhere;border:1px solid var(--msw-border,#aaa);border-radius:6px;padding:9px;font:14px/1.5 monospace;background:var(--msw-bg,inherit);color:var(--msw-ink,inherit)}
    .msw-trace .stream button{display:inline!important;background:transparent!important;color:var(--msw-accent,inherit)!important;cursor:pointer;text-decoration:underline;font:inherit!important;padding:0!important;margin:0!important;border:0!important;width:auto!important;min-height:0!important}
    .msw-trace .menu{background:var(--msw-bg,Canvas);color:var(--msw-ink,CanvasText);border:1px solid var(--msw-border,#aaa);border-radius:6px;max-width:min(90vw,360px);padding:12px}
    .msw-trace .menu::backdrop{background:#0005}
    `);
    const panel=el(box,'details'), summary=el(panel,'summary');
    el(panel,'small',t('hint')).className='hint';
    const controls=p=>{const x=el(p,'div');x.className='controls';return x};
    el(panel,'div',t('ids')+' · '+t('lastdispatch')).className='ids-title';
    const incoming=el(panel,'div');
    incoming.className='incoming';
    const chips=controls(panel),fields=controls(panel);
    chips.className+=' chips';fields.className+=' fields';
    function field(k,values){
        const label=el(fields,'label',t(k));
        if(!values)label.className=k==='general'?'general':'search';
        const e=el(label,values?'select':'input');
        if(values) for(const v of ['all',...values])el(e,'option',t(v)||v).value=v==='all'?'':v;
        else e.type='search';
        e.oninput=()=>schedule(true);
        e.onkeydown=ev=>{if(ev.key==='Enter')ev.preventDefault()};
        return e;
    }
    const cmd=field('cmd',['CMD1','CMD2']),cond=field('condition',['yes','no']),
        kind=field('type',['delay','repeat','error']),src=field('source',['event','timer','set']),
        call=field('call'),query=field('search'),general=field('general');
    general.type='checkbox';general.checked=true;
    const bar=controls(box), back=button(bar,'',()=>{focus=null;schedule(true)}),
        reset=button(bar,t('reset'),clearFilters),status=el(bar,'small');
    bar.className+=' bar';
    const view=el(box,'div');view.className='stream';view.tabIndex=0;
    view.setAttribute('aria-label',area.getAttribute('aria-label')||'Log');
    const dialog=el(box,'dialog');dialog.className='menu';
    const chosen=new Set(), excluded=new Set();
    let focus=null, pending=0, force=true, previous=[],signature='';
    const buffer=MSwitch_logBuffer(area);
    function clearFilters(){
        chosen.clear();excluded.clear();focus=null;
        for(const e of [cmd,cond,kind,src,call,query])e.value='';
        general.checked=true;schedule(true);
    }
    function schedule(rebuild=false){
        force ||= rebuild;
        if(!pending) pending=requestAnimationFrame(render);
    }
    const rows=()=>Array.from(document.querySelectorAll("div[t='1'][name='noshow'][idnumber]"));
    const rowId=r=>String(Number(r.querySelector("select[name^='idreihe']")?.value||r.getAttribute('idnumber')));
    function jump(id){
        const row=rows().find(r=>rowId(r)===id);
        if(!row)return;
        document.querySelector('#mswitch-id-filter [data-filter-id="'+id+'"]')?.click();
        for(let p=row;p;p=p.parentElement)if(p.tagName==='DETAILS')p.open=true;
        row.scrollIntoView({block:'center'});
    }
    function menu(id,isCall){
        dialog.replaceChildren();
        el(dialog,'strong',(isCall?t('call'):'ID')+' '+id);
        const actions=controls(dialog);
        function action(k,fn){button(actions,t(k),()=>{dialog.close();fn();schedule(true)})}
        if(isCall){
            for(const mode of ['follow','exact'])action(mode,()=>{focus={id,mode};call.value=''});
        }else{
            action('only',()=>{chosen.clear();excluded.clear();chosen.add(id)});
            action('add',()=>{excluded.delete(id);chosen.add(id)});
            action('hide',()=>{chosen.delete(id);excluded.add(id)});
            if(rows().some(r=>rowId(r)===id))action('jump',()=>jump(id));
        }
        action('reset',clearFilters);action('close',()=>{});
        dialog.showModal();
    }
    function parse(raw){
        const h=raw.split('\n',1)[0], parts=h.split(' | ');
        const marker=/AUFRUF (START|ENDE)/.test(parts[0]);
        const cid=(parts[marker?3:2]||'').match(/^ID (\d+\.\d+-\d+)\b/)?.[1];
        const start=marker?parts.length:3+(cid?1:0)+(parts[3]?.startsWith('TEST ')?1:0);
        const body=parts.slice(start).join(' | ');
        const safe=body.split(/(?:^|\| )(?:Event|Befehl|Prüfe Aktion|Event empfangen):/i)[0];
        const id=safe.match(/\bID\s*:?\s*(\d+)\b(?![.-])/i)?.[1];
        const link=marker?(h.match(/Ursprungs-Aufruf (\d+\.\d+-\d+)/)||h.match(/Eltern-Aufruf (\d+\.\d+-\d+)/))?.[1]:null;
        return {raw,h,cid,id,link,body,marker,kind:marker?parts[2]||'':'',start};
    }
    // Follow only explicit call links. A check or scheduled timer is not a dispatch.
    function dispatches(records,parents,types){
        const requests=new Map(),events=new Map(),last=new Map(),checks=new Map();
        let entry='';
        const stamp=(r,label)=>r.h.slice(11,19)+' · '+label;
        for(const r of records){
            if(!r.cid)continue;
            if(r.marker){
                if(/AUFRUF START/.test(r.h) && /^(SET |TIMER\b)/.test(r.kind))entry=stamp(r,r.kind);
                continue;
            }
            const req=r.body.match(/^CMD[12] \| ANGEFORDERT \| Quelle: (\w+) \| Event: (.*?) \| IDs: /);
            if(req)requests.set(r.cid,req);
            if(r.body.startsWith('Event empfangen: ')){
                const value=r.body.slice(17).trim();
                entry=stamp(r,value);
                events.set(r.cid,events.has(r.cid)&&events.get(r.cid)!==value?null:value);
            }
            const m=r.body.match(/^(CMD[12]) \| AUSFÜHRUNG: an FHEM\/Perl übergeben \| ID (\d+) \| (.+)$/);
            const check=r.body.match(/^(CMD[12]) \| [^|]+ \| ID (\d+) \| Prüfe Aktion:/);
            if(check)checks.set(check[2],{cid:r.cid,cmd:check[1],time:r.h.slice(11,19)});
            if(m){
                last.set(m[2],{cid:r.cid,cmd:m[1],via:m[3],time:r.h.slice(11,19)});
                checks.delete(m[2]);
            }
        }
        for(const item of [...last.values(),...checks.values()]){
            let id=item.cid,source='',hint='';
            for(let n=0;id && n<=parents.size;n++,id=parents.get(id)){
                const req=requests.get(id),kind=types.get(id)||'';
                if(req){
                    hint=req[1];
                    if(hint==='event' && req[2].trim()){source=t('event')+' · '+req[2].trim();break}
                }
                if(/^SET\s/i.test(kind)||/^TIMER\b/i.test(kind)){source=kind;break}
                if(kind==='NOTIFY'){
                    const value=events.get(id);
                    source=value?t('event')+' · '+value:value===null?t('multiple'):t('event');
                    break;
                }
            }
            if(!source)source=({event:t('event'),timer:t('timer'),set:'SET'})[hint]||t('unknown');
            const via=/^(Delay|Wiederholung)$/.test(item.via)?' · '+item.via:'';
            item.label=item.time+' · '+item.cmd+via+' · '+(source.length>160?source.slice(0,159)+'…':source);
        }
        const headline=entry?t('incoming')+' · '+(entry.length>180?entry.slice(0,179)+'…':entry):'';
        if(incoming.textContent!==headline)incoming.textContent=headline;
        return {last,checks};
    }
    function paint(r){
        const node=document.createElement('span');
        node.style.display='block';
        let offset=0;
        for(const [id,isCall] of [[r.cid,true],[r.id,false]]){
            if(!id)continue;
            const re=isCall?/\bID \d+\.\d+-\d+/:/\bID\s*:?\s*\d+\b/i;
            const m=re.exec(r.h.slice(offset));
            if(!m || !m[0].endsWith(id))continue;
            node.append(r.raw.slice(offset,offset+m.index));
            const b=button(node,m[0],()=>menu(id,isCall));
            b.title=isCall?t('follow'):t('ids');
            offset+=m.index+m[0].length;
        }
        let tail=r.raw.slice(offset);
        if(r.marker && /AUFRUF ENDE/.test(r.h) && /\n-{20,}\s*$/.test(tail)){
            tail=tail.replace(/\s*-{20,}\s*$/,'');
            node.className='call-end';
        }
        node.append(tail);view.append(node);
    }
    function render(){
        pending=0;
        if(box.hidden||area.mswTreeOnly)return;
        const at=view.scrollTop;
        const records=buffer.entries.map(e=>e.parsed||(e.parsed=parse(e.text)));
        const parents=new Map(),types=new Map(),names=new Map();
        const ids=new Set([...chosen,...excluded]);
        for(const r of rows()){
            const id=rowId(r);if(!/^\d+$/.test(id))continue;
            ids.add(id);
            const title=r.querySelector('.mswitch-id-title')?.textContent.trim();
            if(title){
                if(!names.has(id))names.set(id,new Set());
                names.get(id).add(title);
            }
        }
        for(const [id,titles] of names)names.set(id,[...titles].join(' · '));
        for(const r of records){
            if(r.id)ids.add(r.id);
            if(r.cid&&r.marker){
                if(r.link)parents.set(r.cid,r.link);
                types.set(r.cid,r.kind);
            }
        }
        const roots=new Map();
        function root(id){
            if(!id)return '';
            if(roots.has(id))return roots.get(id);
            const path=new Set();
            while(parents.has(id)&&!path.has(id)){path.add(id);id=parents.get(id)}
            for(const p of path)roots.set(p,id);
            return id;
        }
        const latest=dispatches(records,parents,types);
        const list=[...ids].sort((a,b)=>a-b);
        const sig=JSON.stringify([list,[...chosen],[...excluded],[...names]]);
        if(sig!==signature){
            signature=sig;chips.replaceChildren();
            if(!list.length)el(chips,'small',t('empty'));
            for(const id of list){
                const b=button(chips,'',()=>{
                    if(excluded.has(id))excluded.delete(id);
                    else if(chosen.has(id))chosen.delete(id);else chosen.add(id);
                    schedule(true);
                });
                el(b,'span','ID '+id).className='idtag';
                const target=el(b,'span',names.get(id)||'');
                target.className='target';
                b.mswCheck=el(target,'small');b.mswCheck.className='cause';
                b.mswSent=el(target,'small');b.mswSent.className='sent';
                b.mswId=id;
                b.setAttribute('aria-pressed',String(chosen.has(id)));
                if(excluded.has(id))b.style.textDecoration='line-through';
            }
        }
        // Update just the secondary line. Keep focus and button identity on live updates.
        for(const b of chips.children){
            if(!b.mswId)continue;
            const check=latest.checks.get(b.mswId),sent=latest.last.get(b.mswId);
            const first=check?t('checked')+' · '+check.label:'';
            const second=sent?t('sent')+' · '+sent.label:check?'':t('nodispatch');
            if(b.mswCheck.textContent!==first)b.mswCheck.textContent=first;
            if(b.mswSent.textContent!==second)b.mswSent.textContent=second;
        }
        const selected=new Set(),search=query.value.toLowerCase(),needle=call.value.trim();
        const active=focus||chosen.size||excluded.size||!general.checked||cmd.value||cond.value||kind.value||src.value||needle||search;
        const cmdMatch=cmd.value?new RegExp('\\b'+cmd.value+'\\b','i'):null;
        const result=records.filter(r=>{
            r.root=root(r.cid);
            if(focus && (focus.mode==='exact'?r.cid!==focus.id:r.root!==root(focus.id)))return false;
            if(needle && !r.cid?.includes(needle))return false;
            if(search&&!r.raw.toLowerCase().includes(search))return false;
            if(src.value&&!({event:/^NOTIFY/i,timer:/TIMER/i,set:/^SET\b/i}[src.value].test(types.get(r.root)||'')))return false;
            if(cmdMatch&&!cmdMatch.test(r.body+' '+r.kind))return false;
            if(cond.value){
                if(!/\bERFÜLLT\b/i.test(r.body)||(/NICHT ERFÜLLT/i.test(r.body)!==(cond.value==='no')))return false;
            }
            if(kind.value&&!({delay:/delay|verzöger/i,repeat:/wiederhol|repeat/i,error:/\b(?:fehler|warnung|error|warning)\b|fehlgeschlagen/i}[kind.value].test(r.raw+' '+(types.get(r.cid)||''))))return false;
            if(!r.id)return general.checked;
            if(excluded.has(r.id)||chosen.size&&!chosen.has(r.id))return false;
            if(r.root)selected.add(r.root);
            return true;
        }).filter(r=>!chosen.size||r.id||selected.has(r.root));
        summary.textContent=t('title')+(active?' · '+result.length+' / '+records.length:'');
        back.hidden=!focus;back.textContent=focus?t(focus.mode)+' · '+focus.id+' ×':'';
        reset.hidden=!active;
        status.textContent=[!result.length&&active?t('none'):''].filter(Boolean).join(' · ');
        // A rolling window normally only drops a prefix and adds a suffix.
        let skip=result.length?previous.indexOf(result[0]):-1;
        if(force || skip<0 || previous.length-skip>result.length ||
           previous.some((r,i)=>i>=skip && r!==result[i-skip])){
            view.replaceChildren();previous=[];
        }else if(skip){
            for(let i=0;i<skip;i++)view.firstChild.remove();
            previous=previous.slice(skip);
        }
        for(let j=previous.length;j<result.length;j++)paint(result[j]);
        previous=result;force=false;
        view.scrollTop=document.getElementById('autoscroll')?.checked?view.scrollHeight:at;
    }
    function pause(on){
        if(on && dialog.open)dialog.close();
        buffer.sync();
        box.hidden=on;
        if(on)area.style.removeProperty('display');
        else area.style.setProperty('display','none','important');
        schedule(true);
    }
    area.mswFilter={view,pause,update:()=>schedule(),clear:()=>schedule(true)};
    pause(area.dataset.mswDiagnostic==='1');
    area.closest('details')?.addEventListener('toggle',()=>schedule());
    panel.ontoggle=()=>schedule();
}

// Ergänzt das Debug-Log und berücksichtigt die Autoscroll-Einstellung.
function writedebug(line) {
    var textarea = document.querySelector('textarea[id="log"][name="log"]');
    if (!textarea) return;
    const buffer=MSwitch_logBuffer(textarea);
    for(const entry of arguments)buffer.append(decodeURIComponent(entry));
}

// -----------------------------------------------------------------------------
// Event-Verteiler: Einträge bearbeiten und speichern
// -----------------------------------------------------------------------------

function deletedistributor(line) {
    //alert(line);
    if (debug == 'on') {
        console.debug('deletedistributor')
    };

    document.getElementById('aw_dist1').style.display = 'none';
    document.getElementById('line1-' + line).innerHTML = '';
    document.getElementById('line2-' + line).innerHTML = '';
    checkdistricode()
    return;
}

function adddistributor() {
    if (debug == 'on') {
        console.debug('adddistributor')
    }; //alert('line');

    document.getElementById('aw_dist1').style.display = 'none';

    var add = $("#rawcode").html();
    add = add.replace(/LINENUMBER/gi, DISTRIBUTLINES);
    add = add.replace(/line1-/gi, "line1-" + DISTRIBUTLINES);
    add = add.replace(/line2-/gi, "line2-" + DISTRIBUTLINES);
    add = add.replace(/ideventNR/gi, "ideventNR" + DISTRIBUTLINES);
    add = add.replace(/ideventCMD/gi, "ideventCMD" + DISTRIBUTLINES);
    add = add.replace(/ideventID/gi, "ideventID" + DISTRIBUTLINES);
    DISTRIBUTLINES++;
    var old = $("#Distributor").html();
    old = old.replace(/<!--newline-->/gi, add + "<!--newline-->");
    $("#Distributor").html(old);
    checkdistricode()
    return;
}

// Event-Verteiler in der bestehenden Reihenfolge und Kodierung speichern.
function savedistributor() {
    var newidfile = '';
    for (var n = 0; n < DISTRIBUTLINES; n++) {
        var event = $("#ideventNR"+n).val();
        if (event === undefined || event === null || event === 'undefined') continue;
        newidfile += event.replace(/ /g,'[SP]')+'=>cmd'+$("#ideventCMD"+n).val()+'[SP]ID[SP]'+$("#ideventID"+n).val()+'[NL]';
    }
    return MSwitch_Section_Save('distributor','setbridge '+newidfile,newidfile.replace(/\[NL\]/g,'\n').replace(/\[SP\]/g,' '));
}

function checkdistricode() {

    // Bei Änderungen am Event-Verteiler die Sperrfunktion für weitere Bedienelemente aufrufen.
    globallock = ' unsaved disributor ';
    ["aw_md", "aw_trig", "aw_md20", "aw_addevent", "aw_dev"].forEach(lock,);
    randomdev.forEach(lock);
    return;
}

// -----------------------------------------------------------------------------
// Hilfe und kontextbezogene Informationen
// -----------------------------------------------------------------------------

function fullhelp() {
    $("#helptext").css("display", "block");

    var text = MSwitch_UI_Text("js_help_enable") + " <input type='button' value='" + MSwitch_UI_TextAttr("js_yes") +
        "' onclick='javascript: aktivatehelp()'><br><br><br>&nbsp;";

    $("#helptext").html(text);
    $('html, body').animate({
        scrollTop: $("#helptext").offset().top - 80
    }, 500);

    return;
}

async function aktivatehelp() {
    const url=new URL(location.pathname,location.href);
    url.searchParams.set('cmd','attr '+devicename+' MSwitch_Help 1');
    url.searchParams.set('XHR','1');
    try{await MSwitch_SaveRequest(url,'help')}catch(e){return}

    var text = "<br><br>" + MSwitch_UI_Text("js_help_enabled") + " <input type='button' value='" + MSwitch_UI_TextAttr("js_reload_page") +
        "' onclick='javascript: reload()'><br><br><br><br>&nbsp;";

    $("#helptext").html(text);
    $('html, body').animate({
        scrollTop: $("#helptext").offset().top - 80
    }, 500);

    return;
}

// >>> RESET_MSWITCH_MODERN_HELP_20261219_1906 BEGIN
// Nur Modern: Original-Hilfetexte als lesbare Abschnitte statt einer Folge von BRs.
// Die Texte werden bei Bedarf ueber den lesenden GET uiHelp abgerufen.
function MSwitch_Modern_HelpEscape(value) {
    // Vorhandene Entities bleiben Text; auch <X>, <NAME> und Vergleiche bleiben lesbar.
    return String(value == null ? '' : value)
        .replace(/&(?!(?:amp|lt|gt|quot|apos|nbsp|#\d+|#x[0-9a-f]+);)/gi, '&amp;')
        .replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

function MSwitch_Modern_HelpInline(value) {
    // Nur die in den Sprachdateien verwendeten, attributlosen Format-Tags zulassen.
    // Alle anderen Tags bzw. technischen Platzhalter werden wortwoertlich angezeigt.
    var chunks = String(value).split(/(<\/?(?:strong|u|small|b|i|em)>)/gi);
    var stack = [], out = '';
    chunks.forEach(function (chunk) {
        var tag = chunk.match(/^<(\/?)(strong|u|small|b|i|em)>$/i);
        if (!tag) { out += MSwitch_Modern_HelpEscape(chunk); return; }
        var name = tag[2].toLowerCase();
        if (!tag[1]) { stack.push(name); out += '<' + name + '>'; }
        else if (stack[stack.length - 1] === name) { stack.pop(); out += '</' + name + '>'; }
    });
    while (stack.length) out += '</' + stack.pop() + '>';
    return out;
}

function MSwitch_Modern_HelpMarkup(raw, reference) {
    var lines = String(raw).replace(/<br\s*\/?>/gi,'\n')
        .replace(/<hr\s*\/?>/gi,'\n<hr>\n').split(/\r?\n/);
    var sections = [], blocks = [], paragraph = [], items = [], listType = '', strongBlock = [];
    var inStrong = false;
    function flushParagraph() {
        if (!paragraph.length) return;
        blocks.push('<p>' + paragraph.map(MSwitch_Modern_HelpInline).join('\n') + '</p>');
        paragraph = [];
    }
    function flushList() {
        if (!items.length) return;
        var tag = listType === 'ol' ? 'ol' : 'ul';
        blocks.push('<' + tag + '>' + items.join('') + '</' + tag + '>');
        items = []; listType = '';
    }
    function flushStrong() {
        if (!strongBlock.length) return;
        blocks.push('<pre class="msw-help-code">' + strongBlock.map(MSwitch_Modern_HelpEscape).join('\n') + '</pre>');
        strongBlock = [];
    }
    function flush() { flushParagraph(); flushList(); flushStrong(); }
    function section() {
        flush();
        if (blocks.length) sections.push('<section class="msw-help-section">' + blocks.join('') + '</section>');
        blocks = [];
    }
    lines.forEach(function (line) {
        var s = line.trim();
        if (inStrong) {
            if (/<\/strong>/i.test(s)) {
                var last = s.replace(/<\/strong>/i,'').trim();
                if (last) strongBlock.push(last);
                flushStrong(); inStrong = false;
            } else strongBlock.push(s);
            return;
        }
        if (!s) { flush(); return; }
        if (s === '<hr>') { section(); return; }
        if (/^<strong>\s*<\/strong>$/i.test(s)) return;
        if (/^<strong>$/i.test(s)) { flush(); inStrong = true; return; }
        var heading = s.match(/^<strong>(.+)<\/strong>$/i);
        if (heading) {
            if (reference) section(); else flush();
            blocks.push('<h3>' + MSwitch_Modern_HelpInline(heading[1]) + '</h3>');
            return;
        }
        var bullet = s.match(/^[-•]\s+(.+)$/);
        var numbered = s.match(/^(\d+)\.\s+(.+)$/);
        if (bullet || numbered) {
            flushParagraph();
            var type = numbered ? 'ol' : 'ul';
            if (items.length && type !== listType) flushList();
            listType = type;
            items.push('<li' + (numbered ? ' value="' + Number(numbered[1]) + '"' : '') + '>' +
                MSwitch_Modern_HelpInline(numbered ? numbered[2] : bullet[1]) + '</li>');
            return;
        }
        flushList();
        if (/^(?:Hinweis(?:e)?\b|Achtung\b|Wichtig\b|Note\b|Important\b|Warning\b)/i.test(s)) {
            flushParagraph();
            blocks.push('<p class="msw-help-note">' + MSwitch_Modern_HelpInline(s) + '</p>');
            return;
        }
        if (/^(?:\[[^\]]+\]$|(?:TIME|REPEAT|RANDOM|ID|WDAY|WEEKEND|WEEK|CMONTH|CDAY|DATE|ARG)=|(?:set|attr|get|defmod)\s+|\$[A-Z_]+\s*[=~<>]|(?:Format|Syntax|Beispiel\d*|Example\d*)\s*:\s*\S)/i.test(s)) {
            flushParagraph();
            blocks.push('<pre class="msw-help-code">' + MSwitch_Modern_HelpInline(s) + '</pre>');
            return;
        }
        if (s.length < 90 && /:$/.test(s) && !/[<>]/.test(s)) {
            flushParagraph();
            blocks.push('<h3>' + MSwitch_Modern_HelpInline(s.replace(/:$/, '')) + '</h3>');
            return;
        }
        paragraph.push(s);
    });
    section();
    return sections.join('');
}

function MSwitch_Modern_HelpDialog(root, field, raw) {
    var reference = ['set','get','attr'].indexOf(field) !== -1;
    var topicKey = 'help_topic_' + field;
    var topic = MSwitch_UI_Text(topicKey);
    if (!topic || topic === '[' + topicKey + ']') topic = field;
    var title = MSwitch_UI_Text('js_help') + ' · ' + topic;
    var formatted = raw == null ? '' : MSwitch_Modern_HelpMarkup(raw, reference);
    if (!formatted) formatted = '<section class="msw-help-section"><p>' +
        MSwitch_Modern_HelpEscape(MSwitch_UI_Text('js_help_missing')) + '</p></section>';

    if (!document.getElementById('msw-modern-help-style')) {
        var style = document.createElement('style');
        style.id = 'msw-modern-help-style';
        style.textContent = `
.ui-dialog.msw-modern-help-dialog:has(#msw-modern-help-content) {
    box-sizing:border-box; max-width:calc(100vw - 24px);
    padding:0!important; border:1px solid var(--msw-border)!important;
    border-radius:12px!important; background:var(--msw-card)!important;
    color:var(--msw-ink)!important; box-shadow:0 12px 36px rgba(0,0,0,.24);
    font:14px/1.55 system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
}
.msw-modern-help-dialog .ui-dialog-titlebar {
    box-sizing:border-box; display:block!important; min-height:44px;
    padding:10px 14px!important; background:var(--msw-soft)!important;
    background-image:none!important; color:var(--msw-accent)!important;
    border:0!important; border-bottom:1px solid var(--msw-border)!important;
    border-radius:11px 11px 0 0!important;
}
.msw-modern-help-dialog .ui-dialog-titlebar .ui-dialog-title {
    display:block!important; color:var(--msw-accent)!important;
    font-weight:650; font-size:16px; white-space:normal; overflow-wrap:anywhere;
}
.msw-modern-help-dialog .ui-dialog-content {
    box-sizing:border-box; padding:12px!important; min-width:0!important;
    max-height:calc(100vh - 136px); max-height:calc(100dvh - 136px);
    overflow:auto!important; overscroll-behavior:contain;
    background:var(--msw-card)!important; color:var(--msw-ink)!important;
}
#msw-modern-help-content, #msw-modern-help-content * {box-sizing:border-box}
#msw-modern-help-content {
    display:grid; gap:9px; width:100%; min-width:0;
    text-align:left; color:var(--msw-ink); white-space:normal;
    font:14px/1.6 system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
    overflow-wrap:anywhere;
}
#msw-modern-help-content .msw-help-section {
    min-width:0; margin:0; padding:13px;
    border:1px solid var(--msw-border); border-radius:8px;
    background:var(--msw-bg); color:var(--msw-ink);
    display:flow-root;
}
#msw-modern-help-content .msw-help-section > :first-child {margin-top:0!important}
#msw-modern-help-content .msw-help-section > :last-child {margin-bottom:0!important}
#msw-modern-help-content p {margin:0 0 10px; white-space:pre-line}
#msw-modern-help-content h3 {
    margin:15px 0 7px; color:var(--msw-accent);
    font:650 15px/1.4 system-ui,sans-serif; overflow-wrap:anywhere;
}
#msw-modern-help-content ul, #msw-modern-help-content ol {
    margin:0 0 10px; padding-left:22px; list-style-position:outside;
}
#msw-modern-help-content ul {list-style-type:disc}
#msw-modern-help-content ol {list-style-type:decimal}
#msw-modern-help-content li {margin:0 0 5px}
#msw-modern-help-content .msw-help-code {
    display:block; min-width:0; max-width:100%; margin:0 0 10px; padding:9px 10px;
    background:var(--msw-card); color:var(--msw-ink); border:1px solid var(--msw-border);
    border-radius:5px; font:13px/1.55 ui-monospace,SFMono-Regular,Consolas,monospace;
    white-space:pre-wrap; overflow-wrap:anywhere; word-break:normal; overflow:visible;
}
#msw-modern-help-content .msw-help-note {
    background:var(--msw-soft); padding:9px 11px; border-radius:6px;
    border-inline-start:3px solid var(--msw-accent);
}
#msw-modern-help-content small {font-size:inherit}
.msw-modern-help-dialog .ui-dialog-buttonpane {
    margin:0!important; padding:10px 12px!important; border:0!important;
    border-top:1px solid var(--msw-border)!important; border-radius:0 0 11px 11px;
    background:var(--msw-card)!important;
}
.msw-modern-help-dialog .ui-dialog-buttonpane button {
    min-width:88px; min-height:36px; margin:0!important; padding:8px 18px!important;
    border:1px solid var(--msw-accent)!important; border-radius:6px!important;
    background:var(--msw-accent)!important; background-image:none!important;
    color:var(--msw-bg)!important; font:inherit!important; font-weight:600!important;
}
.msw-modern-help-dialog .ui-dialog-buttonpane button:focus-visible {
    outline:2px solid var(--msw-accent); outline-offset:2px;
}
.ui-widget-overlay.msw-modern-help-overlay {
    background:rgba(0,0,0,.32)!important; background-image:none!important; opacity:1!important;
}
@media (max-width:720px) {
    .msw-modern-help-dialog .ui-dialog-content {padding:9px!important}
    #msw-modern-help-content .msw-help-section {padding:11px}
    .msw-modern-help-dialog .ui-dialog-buttonpane .ui-dialog-buttonset {float:none!important; width:100%}
    .msw-modern-help-dialog .ui-dialog-buttonpane button {width:100%; min-height:44px}
}
`;
        document.head.appendChild(style);
    }
    var previousOverlays = Array.from(document.querySelectorAll('.ui-widget-overlay'));
    FW_okDialog('<div id="msw-modern-help-content">' + formatted + '</div>');
    function decorate() {
        var help = document.getElementById('msw-modern-help-content');
        var dialog = help && help.closest('.ui-dialog');
        var content = help && help.closest('.ui-dialog-content');
        if (!dialog || !content) return false;
        if (typeof dialog.mswHelpCleanup === 'function') dialog.mswHelpCleanup();
        dialog.classList.add('msw-modern-help-dialog');
        var keys = ['--msw-bg','--msw-card','--msw-ink','--msw-muted','--msw-border','--msw-accent','--msw-soft'];
        function theme() {
            var palette = window.getComputedStyle(root);
            keys.forEach(function (key) {
                var value = palette.getPropertyValue(key).trim();
                if (value) dialog.style.setProperty(key, value);
            });
        }
        theme();
        var overlays = Array.from(document.querySelectorAll('.ui-widget-overlay')).filter(function (overlay) {
            return previousOverlays.indexOf(overlay) === -1;
        });
        var overlay = overlays.length === 1 ? overlays[0] : null;
        if (overlay) overlay.classList.add('msw-modern-help-overlay');
        var widget = $(content);
        var observer = typeof MutationObserver !== 'undefined' ? new MutationObserver(theme) : null;
        if (observer) observer.observe(root, {attributes:true, attributeFilter:['style']});
        function fit() {
            if (!dialog.isConnected || !dialog.contains(help)) { cleanup(); return; }
            try {
                widget.dialog('option', {
                    title:title,
                    width:Math.max(1, Math.min(reference ? 900 : 720, window.innerWidth - 24)),
                    height:'auto',
                    maxHeight:Math.max(120, window.innerHeight - 24),
                    position:{my:'center', at:'center', of:window, collision:'fit'}
                });
            } catch (e) {
                // Native FHEMWEB-Bedienung und CSS bleiben auch bei aelteren Versionen erhalten.
            }
        }
        function cleanup() {
            window.removeEventListener('resize', fit);
            if (observer) observer.disconnect();
            if (overlay) overlay.classList.remove('msw-modern-help-overlay');
            dialog.classList.remove('msw-modern-help-dialog');
            keys.forEach(function (key) { dialog.style.removeProperty(key); });
            widget.off('dialogclose.mswHelp', cleanup);
            delete dialog.mswHelpCleanup;
        }
        dialog.mswHelpCleanup = cleanup;
        widget.one('dialogclose.mswHelp', cleanup);
        window.addEventListener('resize', fit);
        fit();
        return true;
    }
    if (!decorate()) window.setTimeout(decorate, 0);
}
// <<< RESET_MSWITCH_MODERN_HELP_20261219_1906 END

// Kontext-Hilfe und Config-Service-Attributhilfe ohne Reload anzeigen.
function MSwitch_Help_Open(kind,field) {
    var ticket = ++mswHelpDialogTicket;
    MSwitch_UI_Feedback('msw-help-status',MSwitch_Help_Text('js_help_loading','Loading help…'),'pending',0);
    return MSwitch_Help_Request(kind,field).then(function (raw) {
        if (ticket !== mswHelpDialogTicket) return;
        MSwitch_UI_Feedback('msw-help-status','');
        var root = document.getElementById('msw-modern-root');
        if (root) MSwitch_Modern_HelpDialog(root,field,raw);
        else FW_okDialog('<div>'+MSwitch_Modern_HelpEscape(MSwitch_UI_Text('js_help')+' '+field)+':<br>'+
            (raw === null ? MSwitch_Modern_HelpEscape(MSwitch_UI_Text('js_help_missing')) : MSwitch_Help_Inline(raw))+'</div>');
    }).catch(function () {
        if (ticket === mswHelpDialogTicket)
            MSwitch_UI_Feedback('msw-help-status',MSwitch_Help_Text('js_help_failed','Help could not be loaded. Please try again.'),'error',10000);
    });
}
function hilfe(field) {
    return MSwitch_Help_Open('topic',field);
}
// Der bestehende Config-Service ruft hilfeconfig dynamisch beim Klick auf.
// Die gespeicherte .sysconf und die Config-Datei bleiben unveraendert.
if (typeof CONFIGD !== 'undefined' && CONFIGD === devicename && typeof window.hilfeconfig === 'function')
    window.hilfeconfig = function (field) {return MSwitch_Help_Open('attr',field);};

function MSwitch_Help_VariablesMarkup(texts) {
    var groups = [["date",[["$we / !$we",1],["isday / !isday",2],["$year",3],["$month",4],["$day",5],["$wday",6],["$yday",7],["$hms",8],["$timestamp",9],["$hour / [HOUR]",25],["$min / [MIN]",26],["$sec",27],["$time",28],["[YEAR] / [MONTH] / [DAY] / [YDAY] / [WDAY] / [HMS]",29]]],["device",[["$SELF",10],["$ARG",11],["$EVENT",15],["$EVTFULL",15],["$EVTPART* (1,2,3)",16],["[EV(ENT/TFULL/TPART1,2,3):h*]",17],["$NAME",30],["$ALIAS",31],["MSwitch_Self",32]]],["time",[["[HH:MM-HH:MM]",12],["[HH:MM-HH:MM|1234567]",13],["[!HH:MM-HH:MM]",14]]],["reading",[["[Device:Reading]",18],["[Device:Reading:d]",19],["[ReadingsVal:Device:Reading:Standard]",20],["[ReadingsNum:Device:Reading:Standard]",21],["[ReadingsAge:Device:Reading:Standard]",22],["[AttrVal:Device:Attr:Standard]",23],["[InternalVal:Device:Reading:Standard]",24],["[Device:Reading0::3]",34],["[Device:Reading0::3_time]",35]]],["ops",[["AND / OR / =",33]]]];
    var escapeText = MSwitch_Modern_HelpEscape;
    function value(key) {return Object.prototype.hasOwnProperty.call(texts,key) ? texts[key] : '['+key+']';}
    var html = '';
    groups.forEach(function (group) {
        html += '<div class="msw-vars-group"><div class="msw-vars-heading">' + escapeText(value("js_vars_" + group[0])) + '</div>';
        group[1].forEach(function (entry) {
            html += '<div class="msw-vars-entry"><code>' + escapeText(entry[0]) +
                (entry[1] >= 25 ? ' <small class="msw-vars-ki">Ki</small>' : '') + '</code><div>' +
                escapeText(value("js_var_" + entry[1])) + '</div></div>';
        });
        html += '</div>';
    });
    return html;
}
function MSwitch_Help_LoadVariables(details) {
    if (!details.open || details.dataset.mswHelp === 'pending' || details.dataset.mswHelp === 'loaded') return;
    var target = details.querySelector('.msw-vars-grid');
    if (!target) return;
    details.dataset.mswHelp = 'pending';
    target.textContent = MSwitch_Help_Text('js_help_loading','Loading help…');
    return MSwitch_Help_Request('variables','').then(function (raw) {
        if (raw === null) throw new Error('Missing variable help');
        var texts = JSON.parse(raw);
        if (!texts || typeof texts !== 'object') throw new Error('Invalid variable help');
        target.innerHTML = MSwitch_Help_VariablesMarkup(texts);
        details.dataset.mswHelp = 'loaded';
    }).catch(function () {
        delete details.dataset.mswHelp;
        target.textContent = MSwitch_Help_Text('js_help_failed','Help could not be loaded. Please try again.');
        var retry = document.createElement('button');
        retry.type = 'button';retry.classList.add('msw-modern-control');
        retry.textContent = MSwitch_Help_Text('js_help_retry','Retry');
        retry.addEventListener('click',function () {MSwitch_Help_LoadVariables(details);});
        target.appendChild(retry);
    });
}
document.addEventListener('toggle',function (event) {
    var details = event.target;
    if (details && details.matches && details.matches('details.msw-vars-help')) MSwitch_Help_LoadVariables(details);
},true);

// -----------------------------------------------------------------------------
// Widgets und Befehlsargumente
// -----------------------------------------------------------------------------

// Leert das Argumentfeld und die zugehörige Widget-Ausgabe.
function noarg(target, copytofield) {
    if (debug == 'on') {
        console.debug('noarg')
    };
    document.getElementById(copytofield).value = '';
    document.getElementById(target).innerHTML = '';
    return;
}

// Leert die Felder, wenn keine Aktion ausgewählt ist.
function noaction(target, copytofield) {
    if (debug == 'on') {
        console.debug('noaction')
    };
    document.getElementById(copytofield).value = '';
    document.getElementById(target).innerHTML = '';
    return;
}

// Frontend-Widgets für Gerätebefehle.

function slider(first, step, last, target, copytofield) {
    if (debug == 'on') {
        console.debug('slider')
    };
    var selected = document.getElementById(copytofield).value;
    var selectfield = "<div class='col3'><div class='fhemWidget' cmd='pct' reading='state' dev='webtestdummy' arg='slider,1,10,100' current='farbe test1'></div></div>";
    document.getElementById(target).innerHTML = selectfield + '<br>';
    FW_replaceWidgets();
    return;
}

function textfieldlong(copytofield, target) {
    if (debug == 'on') {
        console.debug('textfield')
    };
    var selected = document.getElementById(copytofield).value;
    var ID = Math.random();
    var ID1 = Math.random();
    var IDFinish = ID1 + ID;
    if (copytofield.indexOf('cmdonopt') != -1) {
        var selectfield = "<input id='" + IDFinish + "' onClick='javascript:bigwindow(this.id);' type='text' size='30' value='" +
            selected + "' onfocus=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target +
            "')\"     onchange=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target + "')\"  >";
        document.getElementById(target).innerHTML = selectfield + '<br>';
    } else {
        var selectfield = "<input id='" + IDFinish + "' onClick='javascript:bigwindow(this.id);' type='text' size='30' value='" +
            selected + "' onfocus=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target +
            "')\" onchange=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target + "')\">";
        document.getElementById(target).innerHTML = selectfield + '<br>';
    }
    return;
}

function setargument(argument1, argument2) {
    var field = document.getElementById(argument1);
    if (field) field.value = argument2;
}

// Wechselt zwischen Widget und direkter Texteingabe.
function changeinput(argument1, argument3, argument4, argument5) {
    var argument2 = argument1 + "_widget";
    var selected = document.getElementById(argument3).value;
    var myRegEx = new RegExp('\\[|\\$|{|\s');
    treffer = selected.match(myRegEx);
    if (treffer !== null) {
        var sel = "";

        sel = MSwitch_UI_Text("js_widget_error");

        FW_okDialog(sel);
        return;
    }

    var test = document.getElementById(argument1).style.display;
    var test1 = document.getElementById(argument2).style.display;
    var oldval = document.getElementById(argument3).value;
    var tofield = argument3 + "_oldval";

    if (test1 == 'none') {
        activate(document.getElementById(argument5).value, argument1, argument4, argument3)
    } else {
        $("#" + argument2 + "").css("display", "none");
    }

    // Sichtbarkeit des Texteingabefelds umschalten.
    if (test == 'none') {
        document.getElementById(tofield).value = oldval;

        $("#" + argument1 + "").css("display", "table-cell");
    } else {
        $("#" + argument1 + "").css("display", "none");
    }

    return;
}

// Erzeugt das FHEMWEB-Widget für das angegebene Eingabefeld.
function makewidget(copytofield, target, werte) {
    var selected = document.getElementById(copytofield).value;

    retoption1 = "<table border ='0'>";
    retoption1 += "<tr>";
    retoption1 += "<td>";
    retoption1 += "<div class='fhemWidget' type='set " + devicename + " wizardcont1 " + copytofield +
        " ' cmd='' reading='container' dev='' arg='" + werte + "' current='" + selected + "'></div>";
    retoption1 += "</td>";
    retoption1 += "</tr>";
    retoption1 += "</table>";

    document.getElementById(target + "_widget").innerHTML = retoption1 + '';

    $("#" + target + "").css("display", "none");

    var datatarget = target;
    return;
}

function textfield(copytofield, target) {
    if (debug == 'on') {
        console.debug('textfield')
    };
    var selected = document.getElementById(copytofield).value;

    if (copytofield.indexOf('cmdonopt') != -1) {
        var selectfield = "<input id='" + copytofield + "_oldval' type='text' size='30' value='" + selected +
            "' onfocus=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target +
            "')\"     onchange=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target + "')\"    >";
        document.getElementById(target).innerHTML = selectfield + '';
    } else {
        var selectfield = "<input id='" + copytofield + "_oldval'  type='text' size='30' value='" + selected +
            "' onfocus=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target +
            "')\" onchange=\"javascript: showtextfield(this.value,'" + copytofield + "','" + target + "')\"  >";
        document.getElementById(target).innerHTML = selectfield + '';
    }
    return;
}

function selectfield(args, target, copytofield) {
    if (debug == 'on') {
        console.debug('selectfield')
    };
    var cmdsatz = args.split(",");
    var selectstart = "<select id=\"" + target + "1\" name=\"" + target + "1\" onchange=\"javascript: aktvalue('" +
        copytofield + "',document.getElementById('" + target + "1').value)\">";
    var selectend = '<\select>';
    var option = '<option value="noArg">noArg</option>';
    var i;
    var len = cmdsatz.length;
    var selected = document.getElementById(copytofield).value;
    for (i = 0; i < len; i++) {
        if (selected == cmdsatz[i]) {
            option += '<option selected value="' + cmdsatz[i] + '">' + cmdsatz[i] + '</option>';
        } else {
            option += '<option value="' + cmdsatz[i] + '">' + cmdsatz[i] + '</option>';
        }
    }
    var selectfield = selectstart + option + selectend;
    document.getElementById(target).innerHTML = selectfield + '<br>';
    return;
}

// Wählt die zur Gerätespezifikation passende Eingabemöglichkeit aus.
function activate(state, target, options, copytofield) {
    // Aufruf aus dem Auswahlfeld.
    if (debug == 'on') {
        console.debug('activate')
    };
    debug = 'state: ' + state + '<br>';
    debug += 'target: ' + target + '<br>';
    debug += 'options: ' + options + '<br>';
    debug += 'copytofield: ' + copytofield + '<br>';

    var globaldetails3 = 'undefined';
    var x = document.getElementsByClassName('devdetails2');
    for (var i = 0; i < x.length; i++) {
        var t = x[i].id;
        globaldetails3 += document.getElementById(t).value;
    }
    if (globaldetails2 && globaldetails2 != 'start') {
        if (globaldetails3 != globaldetails2) {
            globallock = ' unsaved device actions';
            ["aw_dist1", "aw_dist2", "aw_dist", "aw_trig", "aw_md20", "aw_addevent", "aw_dev"].forEach(lock,);
            randomdev.forEach(lock);
        } else {
            ["aw_dist1", "aw_dist2", "aw_dist", "aw_trig", "aw_md20", "aw_addevent", "aw_dev"].forEach(unlock,);
            randomdev.forEach(unlock);
        }
    }
    if (state == 'no_action') {
        var but = target + "_but";
        var widget = target + "_widget";

        $("#" + but + "").css("display", "none");
        $("#" + widget + "").css("display", "none");
        return;
    }

    var optionarray = options.split(" ");
    var werte = new Array();
    for (var key in optionarray) {
        var satz = optionarray[key].split(":");
        var wert1 = satz[0];
        wert3 = satz[1];
        satz.shift();
        var wert2 = satz.join(":");
        werte[wert1] = wert2;
    }
    var devicecmd = new Array();
    if (werte[state] == '') {
        werte[state] = 'textField';
    }
    devicecmd = werte[state].split(",");

    if (devicecmd[0] == 'noArg') {
        noarg(target, copytofield);
    } else if (devicecmd[0] == 'no_Action') {
        noaction();
    } else if (devicecmd[0] == 'textfieldLong') {
        textfieldlong(copytofield, target);
    } else {
        textfield(copytofield, target);
    }

    if (webwidget == 1 && state != '[FREECMD]' && devicecmd[0] != "noArg" && devicecmd[0] != "textField") {
        var selected = document.getElementById(copytofield).value;
        var myRegEx = new RegExp('\\[|\\$|{|\s');
        treffer = selected.match(myRegEx);

        if (werte[state] != "noArg" && treffer === null) {
            makewidget(copytofield, target, werte[state]);

            var r = $("head").attr("root");
            if (r)
                FW_root = r;
            FW_replaceWidgets($("html"));

            var but = target + "_but";
            $("#" + but + "").css("display", "");

            var widget = target + "_widget";
            $("#" + widget + "").css("display", "table-cell");
            return;
        } else if (werte[state] != "noArg" && treffer !== null) {
            makewidget(copytofield, target, werte[state]);

            var r = $("head").attr("root");
            if (r)
                FW_root = r;
            FW_replaceWidgets($("html"));

            var but = target + "_but";
            $("#" + but + "").css("display", "");

            $("#" + target + "").css("display", "table-cell");

            var widget = target + "_widget";
            $("#" + widget + "").css("display", "none");
            return;
        }
    }

    var but = target + "_but";
    var widget = target + "_widget";
    $("#" + but + "").css("display", "none");
    $("#" + widget + "").css("display", "none");

    return;
}

// -----------------------------------------------------------------------------
// Befehle testen und Änderungen verwalten
// -----------------------------------------------------------------------------

// Übergibt einen vorbereiteten Testbefehl an MSwitch und zeigt die Antwort an.
function testcmd(field, cmdname, opt, eventfield) {
    // MSW_RELEASE_TEMP
    if(window.MSwitchDenied?.commands || (cmdname==='FreeCmd' && window.MSwitchDenied?.freecmd))return;
    if (debug == 'on') {
        console.debug('testcmd')
    };
    comand = $("[name=" + field + "]").val();
    comand = comand.trim();

    if (comand == 'no_action') {
        return;
    }

    if (cmdname != 'FreeCmd') {
        comand1 = $("[name=" + opt + "]").val();
        comand = comand + " " + comand1;
        comand = comand.replace(/ /g, '#[sp]');
        comand = comand + " " + eventfield;
        cmd = 'get ' + devicename + ' extcmd ' + cmdname + ' ' + encodeURIComponent(comand);
        window.MSwitchTransport.command(FW_root + '?cmd=' + cmd + '&XHR=1', function (resp) {
            FW_okDialog(resp);
        });
    } else {
        comand = comand.replace(/ /g, '#[sp]')
        comand = comand.replace(/;/g, '#[se]')
        comand = comand.replace(/\n/g, '#[nl]')
        comand = comand + " " + eventfield;
        cmd = 'get ' + devicename + ' extcmd ' + cmdname + ' ' + encodeURIComponent(comand);
        window.MSwitchTransport.command(FW_root + '?cmd=' + cmd + '&XHR=1', function (resp) {
            FW_okDialog(resp);
        });
    }
    return;
}

// Kennzeichnet nicht gespeicherte Triggerdetails und ruft die Sperrfunktion auf.
function closetrigger() {
    if (debug == 'on') {
        console.debug('closetrigger')
    }
    globallock = ' unsaved trigger details';
    ["aw_dist1", "aw_dist2", "aw_dist", "aw_dev", "aw_det", "aw_trig", "aw_md20", "aw_addevent"].forEach(lock,);
    randomdev.forEach(lock);
}

// Ruft die Entsperrfunktion für die Trigger-Bedienelemente auf.
function opentrigger() {
    if (debug == 'on') {
        console.debug('opentrigger')
    }
    ["aw_dist1", "aw_dist2", "aw_dist", "aw_dev", "aw_det", "aw_trig", "aw_md20", "aw_addevent"].forEach(unlock,);
    randomdev.forEach(unlock);
}

// Lädt die Detailseite des aktuellen MSwitch-Geräts neu.
function reload() {
    if (debug == 'on') {
        console.debug('reload')
    }
    window.location.href = "/fhem?detail=" + devicename;
}

function newname() {
    if (debug == 'on') {
        console.debug('newname')
    }
    newname = document.getElementById('newname').value;
    if (devicename == newname) {
        return;
    }
    if (newname == '') {
        return;
    }
    comand = 'rename' + devicename + newname;

    cmd = comand;

    window.location.href = window.MSwitchTransport.append(location.pathname+'?cmd='+encodeURIComponent('rename '+devicename+' '+newname)+'&detail='+encodeURIComponent(newname));
    return;
}

function rename(device) {
    if (debug == 'on') {
        console.debug('rename')
    }

    newname = document.getElementById('ren2_' + device).value;
    if (devicename == device) {
        return;
    }
    if (newname == '') {
        return;
    }

    conf = device + " " + newname;
    var nm = $(t).attr("nm");
    var def = nm + " change_renamed " + encodeURIComponent(conf);
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);

    return;
}

// Sperr- und Entsperrfunktionen für Eingabefelder (derzeit durch vorzeitiges return deaktiviert).
function lock(elem, text) {
    return;

    if (debug == 'on') {
        console.debug('lock')
    }
    if (document.getElementById(elem)) {
        document.getElementById(elem).style.backgroundColor = "#ADADAD";
        document.getElementById(elem).disabled = true;
        if (!document.getElementById(elem).model) {
            document.getElementById(elem).model = document.getElementById(elem).value;
        }
        document.getElementById(elem).value = 'N/A' + globallock;
    }
}

function unlock(elem, index) {
    return;
    if (debug == 'on') {
        console.debug('unlock')
    }
    if (document.getElementById(elem)) {
        document.getElementById(elem).style.backgroundColor = "";
        document.getElementById(elem).disabled = false;
        if (document.getElementById(elem).model === undefined) {
            return;
        }
        document.getElementById(elem).value = document.getElementById(elem).model;
    }
}

// Kodiert die Konfiguration für die Übergabe an MSwitch.
function saveconfig(conf) {
    if (debug == 'on') {
        console.debug('saveconfig')
    };
    conf = conf.replace(/\n/g, '#[EOL]'); // !!!
    conf = conf.replace(/:/g, '#c[dp]');
    conf = conf.replace(/;/g, '#c[se]');
    conf = conf.replace(/ /g, '#c[sp]');
    var nm = $(t).attr("nm");
    var def = nm + " saveconfig " + encodeURIComponent(conf);
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
}

// >>> MSW_MODERN_BIGWINDOW BEGIN: optische Anpassung des nativen FHEM-Dialogs.
// Nur der erweiterte MSwitch-Editor wird markiert; FW_okDialog bleibt unverändert.
function MSwitch_Modern_BigWindow(root, previousOverlays) {
    var textarea = document.getElementById('valtrans');
    var dialog = textarea && textarea.closest('.ui-dialog');
    var content = textarea && textarea.closest('.ui-dialog-content');
    if (!root || !dialog || !content) return false;

    if (!document.getElementById('msw-bigwindow-style')) {
        var style = document.createElement('style');
        style.id = 'msw-bigwindow-style';
        style.textContent = `
.ui-dialog.msw-bigwindow-dialog:has(#valtrans) {
    box-sizing:border-box; max-width:calc(100vw - 24px);
    padding:0!important; border:1px solid var(--msw-border)!important;
    border-radius:12px!important; background:var(--msw-card)!important;
    color:var(--msw-ink)!important;
    box-shadow:0 12px 36px rgba(0,0,0,.24);
    font-family:system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
    font-size:14px; line-height:1.45;
}
.msw-bigwindow-dialog:has(#valtrans) .ui-dialog-titlebar {
    box-sizing:border-box; min-height:24px;
    border:0!important; border-bottom:1px solid var(--msw-border)!important;
    border-radius:11px 11px 0 0!important; background:var(--msw-soft)!important;
    color:var(--msw-ink)!important;
}
.msw-bigwindow-dialog:has(#valtrans) .ui-dialog-content {
    box-sizing:border-box; padding:14px!important;
    max-height:calc(100vh - 112px); max-height:calc(100dvh - 112px);
    overflow:auto!important; min-width:0!important;
    background:var(--msw-card)!important; color:var(--msw-ink)!important;
}
.msw-bigwindow-dialog:has(#valtrans) div:has(> #valtrans) {
    width:100%; min-width:0; white-space:normal!important;
}
.msw-bigwindow-dialog:has(#valtrans) div:has(> #valtrans) > br {display:none}
.msw-bigwindow-dialog #valtrans {
    box-sizing:border-box!important; display:block; width:100%!important;
    max-width:100%; min-width:0; height:clamp(150px,34vh,380px);
    padding:12px; margin:0; resize:vertical;
    border:1px solid var(--msw-border)!important; border-radius:7px;
    background:var(--msw-bg)!important; color:var(--msw-ink)!important;
    font:13px/1.55 ui-monospace,SFMono-Regular,Consolas,monospace;
}
.msw-bigwindow-dialog #valtrans:focus {
    outline:2px solid var(--msw-accent)!important; outline-offset:1px;
    border-color:var(--msw-accent)!important;
}
.msw-bigwindow-dialog:has(#valtrans) .ui-dialog-buttonpane {
    margin:0!important; padding:9px 14px!important;
    border:0!important; border-top:1px solid var(--msw-border)!important;
    border-radius:0 0 11px 11px; background:var(--msw-card)!important;
}
.msw-bigwindow-dialog:has(#valtrans) .ui-dialog-buttonpane button {
    min-width:80px; min-height:34px; margin:0!important; padding:6px 16px!important;
    border:1px solid var(--msw-accent)!important; border-radius:6px!important;
    background:var(--msw-accent)!important; color:var(--msw-bg)!important;
    font:inherit!important; font-weight:600!important; cursor:pointer;
}
.msw-bigwindow-dialog:has(#valtrans) .ui-dialog-buttonpane button:hover {filter:brightness(.92)}
.msw-bigwindow-dialog:has(#valtrans) :is(button,input[type="button"]):focus-visible {
    outline:2px solid var(--msw-accent); outline-offset:2px;
}
.msw-bigwindow-dialog:has(#valtrans) input[type="button"] {
    border:1px solid var(--msw-border)!important; border-radius:5px;
    background:var(--msw-bg)!important; color:var(--msw-accent)!important;
    font:inherit; padding:4px 8px; cursor:pointer;
}
.msw-bigwindow-dialog .msw-vars-help {margin-top:12px;border:1px solid var(--msw-border);border-radius:8px;overflow:hidden;white-space:normal}
.msw-bigwindow-dialog .msw-vars-help summary {padding:12px;cursor:pointer;background:var(--msw-soft);color:var(--msw-accent);font-weight:600}
.msw-bigwindow-dialog .msw-vars-grid {display:grid;grid-template-columns:minmax(0,1fr);gap:8px;padding:8px}
.msw-bigwindow-dialog .msw-vars-group {border:1px solid var(--msw-border);border-radius:6px;min-width:0;overflow:hidden}
.msw-bigwindow-dialog .msw-vars-heading {padding:6px 10px;background:var(--msw-soft);color:var(--msw-accent);font-weight:600}
.msw-bigwindow-dialog .msw-vars-entry {display:grid;grid-template-columns:minmax(0,38%) minmax(0,1fr);gap:10px;padding:5px 10px;overflow-wrap:anywhere;line-height:1.35;color:var(--msw-ink);align-items:start;background:var(--msw-card)}
.msw-bigwindow-dialog .msw-vars-entry:nth-child(even) {background:var(--msw-bg)}
.msw-bigwindow-dialog .msw-vars-entry + .msw-vars-entry {border-top:1px solid var(--msw-border)}
.msw-bigwindow-dialog .msw-vars-entry code {display:block;color:var(--msw-accent);font-weight:600;white-space:normal;overflow-wrap:anywhere}
.msw-bigwindow-dialog .msw-vars-ki {font-weight:normal;opacity:.65;font-size:.75em}
@media(max-width:600px){.msw-bigwindow-dialog .msw-vars-entry {grid-template-columns:minmax(0,1fr);gap:2px}}
.ui-widget-overlay.msw-bigwindow-overlay {
    background:rgba(0,0,0,.32)!important; background-image:none!important; opacity:1!important;
}
@media (max-width:600px) {
    .msw-bigwindow-dialog:has(#valtrans) .ui-dialog-content {padding:10px!important}
    .msw-bigwindow-dialog #valtrans {font-size:16px; padding:9px; height:clamp(130px,35vh,300px)}
}
`;
        document.head.appendChild(style);
    }

    // FHEM legt jQuery-UI-Dialog und Overlay ausserhalb von #msw-modern-root an.
    // Deshalb gezielt nur diesen Dialog mit den ermittelten Theme-Variablen versorgen.
    if (typeof dialog.mswBigWindowCleanup === 'function') dialog.mswBigWindowCleanup();
    dialog.classList.add('msw-bigwindow-dialog');
    var keys = ['--msw-bg','--msw-card','--msw-ink','--msw-muted','--msw-border','--msw-accent','--msw-soft'];
    function theme() {
        var palette = window.getComputedStyle(root);
        keys.forEach(function (key) {
            var value = palette.getPropertyValue(key).trim();
            if (value) dialog.style.setProperty(key, value);
        });
    }
    theme();
    var observer = typeof MutationObserver !== 'undefined' ? new MutationObserver(theme) : null;
    if (observer) observer.observe(root, {attributes:true, attributeFilter:['style']});

    // Nur das durch diesen Aufruf neu hinzugekommene modale Overlay gestalten.
    var overlays = Array.from(document.querySelectorAll('.ui-widget-overlay')).filter(function (overlay) {
        return previousOverlays.indexOf(overlay) === -1;
    });
    var overlay = overlays.length === 1 ? overlays[0] : null;
    if (overlay) overlay.classList.add('msw-bigwindow-overlay');

    // Native jQuery-UI-Positionierung und Bedienung (OK, ESC, Drag) beibehalten.
    var widget = $(content);
    function fit() {
        if (!dialog.isConnected || !dialog.contains(textarea)) {
            cleanup();
            return;
        }
        try {
            widget.dialog('option', {
                width:Math.max(1, Math.min(1320, window.innerWidth - 24)),
                position:{my:'center', at:'center', of:window, collision:'fit'}
            });
        } catch (e) {
            // Ältere FHEMWEB-Varianten: CSS bleibt wirksam, Dialogfunktion unberührt.
        }
    }
    function cleanup() {
        window.removeEventListener('resize', fit);
        if (observer) observer.disconnect();
        if (overlay) overlay.classList.remove('msw-bigwindow-overlay');
        dialog.classList.remove('msw-bigwindow-dialog');
        keys.forEach(function (key) { dialog.style.removeProperty(key); });
        widget.off('dialogclose.mswBigWindow', cleanup);
        delete dialog.mswBigWindowCleanup;
    }
    dialog.mswBigWindowCleanup = cleanup;
    widget.one('dialogclose.mswBigWindow', cleanup);
    window.addEventListener('resize', fit);
    fit();
    return true;
}
// <<< MSW_MODERN_BIGWINDOW END

// Erweiterter Eingabedialog für Schaltbedingungen.

// Öffnet den erweiterten Eingabedialog.
function bigwindow(targetid, fromsc, type) {
    if (debug == 'on') {
        console.debug('bigwindow')
    };

    if (typeof fromsc == 'undefined') {
        fromsc = "noweb";
    }

    if (typeof type == 'undefined') {
        type = 0;
    }

    targetval = document.getElementById(targetid).value;
    targetval = targetval.replace(/\u2424/g, '\n');
    sel = '<div style="white-space:nowrap;"><br>';
    sel = sel + '<textarea id="valtrans" cols="130" name="TextArea1" rows="10" onChange="bigwindowformat(\'' + targetid +
        '\',\'' + fromsc + '\')">' + targetval + '</textarea>';
    sel = sel + '</div>';

    if (type === 1) {
        sel = sel + varinf;
    }

    // Die klassische Ansicht und alle anderen FHEM-Dialoge bleiben unveraendert.
    var modernRoot = document.getElementById('msw-modern-root');
    var modernEditor = modernRoot && modernRoot.contains(document.getElementById(targetid));
    var previousOverlays = modernEditor ? Array.from(document.querySelectorAll('.ui-widget-overlay')) : [];
    FW_okDialog(sel, '');
    if (modernEditor && !MSwitch_Modern_BigWindow(modernRoot, previousOverlays)) {
        // Falls FHEMWEB den Dialog erst im naechsten Task anlegt.
        window.setTimeout(function () { MSwitch_Modern_BigWindow(modernRoot, previousOverlays); }, 0);
    }
}

// Überträgt den Inhalt des erweiterten Eingabedialogs zurück in das Zielfeld.
function bigwindowformat(targetid, fromsc) {
    if (debug == 'on') {
        console.debug('bigwindowformat')
    };
    var value = document.getElementById('valtrans').value

    if (fromsc == "web") {
        value = value.replace(/\n/g, '\u2424');
    }
    document.getElementById(targetid).value = value;
}

// Eine Gerätegruppe anzeigen.
function showgroup(group) {
    cmd = 'set ' + devicename + ' showgroup ' + group;
    window.MSwitchTransport.command(FW_root + '?cmd=' + encodeURIComponent(cmd) + '&XHR=1');
    return;
}

// Ausgewählte Logeinträge löschen.
function deletelog() {
    if (debug == 'on') {
        console.debug('deletelog')
    };
    anzahl = document.getElementById('dellog').value;
    arg = '';
    for (i = 1; i < anzahl; i++) {
        test = document.getElementById('Checkbox-' + i).checked;
        if (document.getElementById('Checkbox-' + i).checked) {
            arg = arg + i + ',';
        }
    }
    conf = arg;
    var nm = $(t).attr("nm");
    var def = nm + " deletesinglelog " + encodeURIComponent(conf);
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
    return;
}

// MSwitch-Gerät zurücksetzen.
function reset(option) {
    if (debug == 'on') {
        console.debug('reset')
    };
    var nm = $(t).attr("nm");

    if (option == "check") {
        var def = nm + " reset_device";
    } else {
        var def = nm + " reset_device checked";
    }
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
    return;
}

// -----------------------------------------------------------------------------
// Geräte auswählen, suchen und verwalten
// -----------------------------------------------------------------------------

// Ausgewählte Geräte übernehmen.
function selectdevices() {
    var ausw = document.getElementById('affected_second_devices');
    for (i = 0; i < ausw.options.length; i++) {
        var pos = ausw.options[i];
        if (pos.selected) {
            if (ALLDEVICESSELECTED.includes(pos.value)) {
                continue;
            }

            ALLDEVICESSELECTED.unshift(pos.value);
        }

        // Auf Dubletten prüfen.
        const filteredArray = ALLDEVICESSELECTED
        var selectElement = document.getElementById('affected_third_devices');
        for (var key in filteredArray) {

            //alert(key);
            if (filteredArray[key] != "") {
                var option = new Option(filteredArray[key], filteredArray[key]);
                selectElement.options[key] = option;
            }
        }
    }
    return;
}

// Geräte aus der Auswahl entfernen.
function deletedevices() {
    var NEWLIST = [];
    var ausw = document.getElementById('affected_third_devices');
    for (i = 0; i < ausw.options.length; i++) {
        var pos = ausw.options[i];
        if (pos.selected) {
            continue;
        }
        NEWLIST.unshift(pos.value);
    }

    var select = document.getElementById("affected_third_devices");
    var length = select.options.length;
    for (i = length - 1; i >= 0; i--) {
        select.options[i] = null;
    }

    var selectElement = document.getElementById('affected_third_devices');
    for (var key in NEWLIST) {
        var option = new Option(NEWLIST[key], NEWLIST[key]);
        selectElement.options[key] = option;
    }
    ALLDEVICESSELECTED = NEWLIST;
    var length = select.options.length;
    if (length < 1) {
        $(affected_third_devices).css("width", "175px");
    } else {
        $(affected_third_devices).css("width", "");
    }
    return;
}

// Filtert die Geräteauswahl.
function searchdevice() {
    var value = document.getElementById('searchstring').value;
    var akttype = document.getElementById('modtype').value;
    var regex = new RegExp(value, 'gi');
    var NEWLIST = [];
    var NEWLISTALIAS = [];
    var NEWLISTTYPES = [];
    for (var key in ALLDEVICES) {
        var testdevice = ALLDEVICES[key] + "(a:" + ALLDEVICESALIAS[key] + ")";
        treffer = testdevice.match(regex);

        if (treffer === null) {} else {
            if (akttype == ".*" || akttype == ALLDEVICESTYPE[key]) {
                NEWLIST.push(ALLDEVICES[key]);
                NEWLISTALIAS.push(ALLDEVICESALIAS[key]);
                NEWLISTTYPES.push(ALLDEVICESTYPE[key]);
            }
        }
    }

    var select = document.getElementById("affected_second_devices");
    var length = select.options.length;

    for (i = length - 1; i >= 0; i--) {
        select.options[i] = null;
    }

    var selectElement = document.getElementById('affected_second_devices');

    if (value == "" && akttype == ".*") {
        NEWLIST = ALLDEVICES;
        NEWLISTALIAS = ALLDEVICESALIAS;
    }

    for (var key in NEWLIST) {
        if (NEWLIST[key] == "") {
            continue;
        }
        var option = new Option(NEWLIST[key], NEWLIST[key]);
        var option = new Option(NEWLIST[key] + " (a:" + NEWLISTALIAS[key] + ")", NEWLIST[key]);
        selectElement.options[key] = option;
    }
    return;
}

// Filtert die Liste der möglichen Triggergeräte.
function searchtriggerdevice() {
    var value = document.getElementById('searchstringtrigger').value;
    var selectElement = document.getElementById('trigdevnew');
    var regex = new RegExp(value, 'gi');
    var NEWLIST = [];
    var NEWLISTALIAS = [];

    for (var key in ALLDEVICESTOTRIGGERZUSATZ) {
        var testdevice = ALLDEVICESTOTRIGGERZUSATZ[key];
        treffer = testdevice.match(regex);

        if (treffer === null) {} else {
            NEWLISTALIAS.push(ALLDEVICESTOTRIGGERZUSATZ[key]);
            NEWLIST.push(ALLDEVICESTOTRIGGER[key]);
        }
    }

    var length = selectElement.options.length;

    for (i = length - 1; i >= 0; i--) {
        selectElement.options[i] = null;
    }

    for (var key in NEWLIST) {
        if (NEWLIST[key] == "") {
            continue;
        }
        var option = new Option(NEWLISTALIAS[key], NEWLIST[key]);
        selectElement.options[key] = option;

        if (NEWLIST[key] == DEVICETOTRIGGERSELECT) {
            selectElement.options[key].selected = true;
        }
    }

    if (NEWLIST.length < 10) {
        selectElement.size = NEWLIST.length;
    } else {
        selectElement.size = "1";
    }
}

// Ausgewählte Events aus dem Monitor in das Eingabefeld übertragen.

// Überträgt die Auswahl aus dem Eventmonitor in das Event-Eingabefeld.
function transferevent() {
    if (debug == 'on') {
        console.debug('transferevent')
    };
    var values = $('#lf').val();
    if (values) {
        var string = values.join(',');
        document.getElementById('add_event').value = string;
    }
}

// Sortierreihenfolge aendern, ohne Seitennavigation oder Austausch der Zweige.
// Die serverseitige Sortierung bleibt massgeblich; lokale Eingaben bleiben im DOM.
function MSwitch_Sort_Reorder(rows, order) {
    var byKey = new Map(), parent = rows.length ? rows[0].parentNode : null;
    rows.forEach(function (row) {
        var base = row.querySelector('input[id$="-SAVE"]');
        if (!base || row.parentNode !== parent || byKey.has(base.id.slice(0,-5)))
            throw new Error('Invalid branch list');
        byKey.set(base.id.slice(0,-5),row);
    });
    if (order.length !== rows.length || new Set(order).size !== order.length ||
        order.some(function (key) { return !byKey.has(key); }))
        throw new Error('Branch order mismatch');
    if (!parent || order.every(function (key,index) {return byKey.get(key) === rows[index];})) return;
    // Originale Knoten verschieben: keine Neuanlage, keine Initialisierung,
    // keine Aenderung von Werten, Dirty-Baselines oder laufenden Monitoren.
    var anchor = rows[rows.length-1].nextSibling;
    order.forEach(function (key) { parent.insertBefore(byKey.get(key),anchor); });
}
function changesort(select) {
    select = select || document.getElementById('sort');
    if (!select) return;
    var saved = select.dataset.mswSavedSort;
    if (typeof saved === 'undefined') {
        var initial = Array.from(select.options).find(function (option) {return option.defaultSelected;});
        saved = initial ? initial.value : select.options[0].value;
        select.dataset.mswSavedSort = saved;
    }
    var mode = select.value;
    if (MSwitch_Section_Conflict()) {
        select.value = saved;
        MSwitch_Section_Wait();
        return;
    }
    function feedback(key,fallback,tone,timeout) {
        MSwitch_UI_Feedback('msw-sort-status',MSwitch_Trigger_Text(key,fallback),tone,timeout);
    }
    mswSectionBusy = true;
    select.disabled = true;
    select.setAttribute('aria-busy','true');
    feedback('js_sort_pending','Sorting command branches…','pending',0);
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+devicename+' sort_device '+mode+' ajax');
    url.searchParams.set('XHR','1');
    var confirmed = false;
    return MSwitch_SaveRequest(url,'sort').then(function (response) {
        MSwitch_Diag_CheckBlocked(response);
        var result = JSON.parse(response);
        if (!result || result.device !== devicename || result.mode !== mode || typeof result.order !== 'string')
            throw new Error('Sort not confirmed');
        confirmed = true;
        select.dataset.mswSavedSort = mode;
        select.value = mode;
        var rows = Array.from(document.querySelectorAll('div[t="1"][idnumber]')).filter(function (row) {
            return row.getAttribute('nm') === devicename;
        });
        MSwitch_Sort_Reorder(rows,result.order ? result.order.split(',') : []);
        feedback('js_sort_success','Command branches sorted.','success',3500);
    }).catch(function (error) {
        if (!confirmed) select.value = saved;
        if (!confirmed && MSwitch_Diag_ShowBlocked(error,'msw-sort-status')) return;
        if (confirmed) feedback('js_sort_mismatch','Sort saved, but displayed branches do not match the server.','error',12000);
        else if(error.mswReason)MSwitch_UI_Feedback('msw-sort-status',error.mswReason,'error',12000);
        else feedback('js_sort_failed','Sorting could not be confirmed. Please retry.','error',10000);
    }).finally(function () {
        select.disabled = false;
        select.removeAttribute('aria-busy');
        mswSectionBusy = false;
    });
}

// Gerät zu MSwitch hinzufügen.
function addevice(device) {
    if (debug == 'on') {
        console.debug('adddevice')
    };
    var nm = $(t).attr("nm");
    var def = nm + " add_device " + device;
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
}

// Gerät aus MSwitch entfernen.
function deletedevice(device) {
    if (debug == 'on') {
        console.debug('deletedevice')
    };
    var nm = $(t).attr("nm");
    var def = nm + " del_device " + device;
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
}

// Ausgewählten Befehlswert in das Zielfeld übernehmen.
function aktvalue(target, cmd) {
    if (debug == 'on') {
        console.debug('aktvalue')
    };
    document.getElementById(target).value = cmd;
    return;
}

// Sequenzdaten über Writesequenz an MSwitch übergeben.
function writeattr() {
    if (debug == 'on') {
        console.debug('writeattr')
    };
    conf = '';
    var nm = $(t).attr("nm");
    var def = nm + " Writesequenz " + encodeURIComponent(conf);
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
}

// Loganzeige und gespeichertes Log leeren.
function clearlog() {
    if (debug == 'on') {
        console.debug('clearlog')
    };

    clearlogwindow()
    window.MSwitchTransport.command(FW_root + '?cmd=set ' + devicename + ' clearlog &XHR=1');
    return;
}

// Nur das angezeigte Logfenster leeren.
function clearlogwindow() {
    if (debug == 'on') {
        console.debug('clearlogwindow')
    };
    const area = document.querySelector('textarea[id="log"][name="log"]');
    if(area)MSwitch_logBuffer(area).clear();
    return;
}
// Systemkonfiguration an MSwitch übermitteln.

function savesys(conf) {
    if (debug == 'on') {
        console.debug('savesys')
    };

    /* conf = conf.replace(/:/g,'#[dp]');
    conf = conf.replace(/;/g,'#[se]');
    conf = conf.replace(/ /g,'#[sp]');
    conf = conf.replace(/'/g,'#[st]');
    conf = conf.replace(/\t/g,'#[tab]');
     */

    conf = conf.replace(/&nbsp;/g, '&#160')

    //alert(conf);

    //return;
    conf = str2hex(conf);

    //

    var nm = $(t).attr("nm");
    var def = nm + " savesys " + encodeURIComponent(conf);

    var def = nm + " savesys " + conf;

    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
}

// Widget-Wert in die zugehörigen Eingabefelder übernehmen.
function showValue(newValue, copytofield, target) {
    if (debug == 'on') {
        console.debug('showValue')
    };
    var opt = target + '_opt';
    document.getElementById(opt).value = newValue;
    document.getElementById(copytofield).value = newValue;
}

// Wert eines Cookies auslesen.

function getCookieValue(a) {
    const b = document.cookie.match('(^|;)\\s*' + a + '\\s*=\\s*([^;]+)');
    return b ? b.pop() : '';
}

function showtextfield(newValue, copytofield, target) {
    if (debug == 'on') {
        console.debug('showtextfield')
    };
    //alert("showtextfield");
    document.getElementById(copytofield).value = newValue;
}

// Event zur Prüfung an MSwitch übergeben.
function checkevent(event) {
    if (debug == 'on') {
        console.debug('checkevent')
    };
    event = event.replace(/ /g, '~');
    cmd = 'get ' + devicename + ' checkevent ' + event;
    window.MSwitchTransport.command(FW_root + '?cmd=' + encodeURIComponent(cmd) + '&XHR=1');
}

// Übergibt eine Bedingung zur Prüfung an MSwitch.
function checkcondition(condition, event) {
    if (debug == 'on') {
        console.debug('checkcondition')
    }
    var selected = document.getElementById(condition).value;
    if (selected == '') {
        var textfinal = "<div style ='font-size: medium;'>" + NOCONDITION + "</div>";
        FW_okDialog(textfinal);
        return;
    }

    //selected = selected.replace(/\./g,'#[pt]'); // !!!
    //selected = selected.replace(/:/g,'#[dp]');
    //selected= selected.replace(/~/g,'#[ti]');
    //event = event.replace(/~/g,'#[ti]');

    selected = selected.replace(/\|/g, '(DAYS)'); // !!!
    selected = selected.replace(/ /g, '#[sp]');
    event = event.replace(/ /g, '#[sp]');

    transfer = selected + '|' + event;
    transfer = str2hex(transfer);

    cmd = 'get ' + devicename + ' checkcondition ' + transfer;

    window.MSwitchTransport.command(FW_root + '?cmd=' + cmd + '&XHR=1', function (resp) {
        FW_okDialog(resp);
    });
}

$(document).on('click', '#trigon', function () {
    trigon = $("[name=trigon]").val();
    $("#add_event").val(trigon);
    return;
});

$(document).on('click', '#trigoff', function () {
    trigoff = $("[name=trigoff]").val();
    $("#add_event").val(trigoff);
    return;
});

$(document).on('click', '#trigcmdoff', function () {
    trigcmdoff = $("[name=trigcmdoff]").val();
    $("#add_event").val(trigcmdoff);
    return;
});

$(document).on('click', '#trigcmdon', function () {
    trigcmdon = $("[name=trigcmdon]").val();
    $("#add_event").val(trigcmdon);
    return;
});
// Eventmonitor ein- und ausschalten.

$(document).on('change', '#eventmonitor', function () {
    MSwitch_EventMonitor_Set(this);
});

// Live-Logging ein- und ausschalten.

$("#activelog").click(function () {
    var checka = $("[name=activelogging]").prop("checked") ? "1" : "0";
    var arg = "set eventtest logging";
    const url=new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+devicename+' logging '+checka);
    url.searchParams.set('XHR','1');
    this.disabled=true;
    MSwitch_SaveRequest(url,'logging').catch(()=>{this.checked=checka!=='1'}).finally(()=>{this.disabled=false});
    return;
});

// Klick-Ereignisse der MSwitch-Bedienelemente.
// Trigger-Ereignisse bearbeiten (#aw_md).
$(document).on('click', '#aw_md', function (event) {
    event.preventDefault();
    var values = ['trigon','trigoff','trigcmdon','trigcmdoff'].map(function (name) {
        return String($('[name='+name+']').val() || 'no_trigger');
    });
    if (values[2] === values[0] && values[0] !== 'no_trigger') { FW_okDialog(MSwitch_UI_Text('js_trigger_on')); return; }
    if (values[3] === values[1] && values[1] !== 'no_trigger') { FW_okDialog(MSwitch_UI_Text('js_trigger_off')); return; }
    if (values[0] === values[1] && values[0] !== 'no_trigger') { FW_okDialog(MSwitch_UI_Text('js_trigger_same')); return; }
    var e = values.map(function (v) { return v.replace(/ /g,'~'); });
    return MSwitch_Section_Save('trigger-3','trigger '+e[0]+' '+e[1]+' nosave '+e[2]+' '+e[3],
        e.map(function (v) { return v.replace(/~/g,' '); }));
});

// Permanente Eventspeicherung: Checkbox und Warnung spiegeln ausschliesslich .Trigger_log.
// Vorhandener setreading-Befehl, danach serverseitigen Zustand aus der Detailansicht pruefen.
// Kein Reload, keine Aenderung an Eventliste, Live-Monitor oder anderen Readings.
var mswEventSaveBusy = false;
function MSwitch_EventSave_State(container) {
    var header = container.getElementById('msw-header-eventsave');
    var checkbox = container.getElementById('eventsave');
    var field = header || checkbox;
    var state = field && field.dataset.mswEventsave;
    return state === 'on' || state === 'off' ? state : null;
}
function MSwitch_EventSave_Sync(state) {
    if (state !== 'on' && state !== 'off') return;
    var checkbox = document.getElementById('eventsave');
    var header = document.getElementById('msw-header-eventsave');
    if (checkbox) { checkbox.checked = state === 'on'; checkbox.dataset.mswEventsave = state; }
    if (header) { header.hidden = state !== 'on'; header.dataset.mswEventsave = state; }
}
// Rueckmeldungen als schwebende, zeitlich begrenzte Hinweise ausgeben.
// Weder Kopfzeile noch Event-Zeile aendern dabei ihre Groesse.
function MSwitch_UI_Feedback(id, message, tone, timeout) {
    var item = document.getElementById(id);
    if (!message) {
        if (item) {
            clearTimeout(item.mswHideTimer);
            item.hidden = true;
            item.textContent = '';
        }
        return;
    }
    var stack = document.getElementById('msw-feedback-stack');
    if (!stack) {
        stack = document.createElement('div');
        stack.id = 'msw-feedback-stack';
        stack.className = 'msw-feedback-stack';
        // Auch die klassische Ansicht hat kein modernes Stylesheet.
        stack.style.cssText = 'position:fixed;right:16px;bottom:16px;z-index:10001;display:flex;flex-direction:column;align-items:flex-end;gap:8px;max-width:calc(100vw - 32px);pointer-events:none';
        var root = document.getElementById('msw-modern-root');
        if (root) {
            var theme = getComputedStyle(root);
            stack.style.setProperty('--msw-feedback-bg',theme.getPropertyValue('--msw-card').trim());
            stack.style.setProperty('--msw-feedback-ink',theme.getPropertyValue('--msw-ink').trim());
        }
        document.body.appendChild(stack);
    }
    if (!item) {
        item = document.createElement('span');
        item.id = id;
    }
    if (item.parentNode !== stack) stack.appendChild(item);
    item.className = 'msw-feedback-toast';
    item.style.cssText = 'box-sizing:border-box;max-width:min(360px,100%);padding:10px 14px;border:1px solid #b8b8b8;border-left:4px solid #777;border-radius:7px;box-shadow:0 3px 14px #0003;background:var(--msw-feedback-bg,#fff);color:var(--msw-feedback-ink,#333);font:inherit;font-size:13px;line-height:1.4;overflow-wrap:anywhere;white-space:normal';
    item.style.borderLeftColor = tone === 'success' ? '#26834a' : tone === 'error' ? '#c43d3d' : tone === 'warning' ? '#b98525' : '#777';
    item.setAttribute('role','status');
    item.setAttribute('aria-live',tone === 'error' ? 'assertive' : 'polite');
    item.dataset.tone = tone;
    clearTimeout(item.mswHideTimer);
    item.hidden = false;
    item.textContent = message;
    if (timeout) item.mswHideTimer = setTimeout(function () { item.hidden = true; },timeout);
}
// Level-8-Sperre: nur die eindeutige Serverantwort als erwartete Ablehnung anzeigen.
function MSwitch_Diag_BlockText(value) {
    var response = String(value && value.message ? value.message : value || '').trim();
    const match=/^MSW_SAVE_LOCK_(REGRESSION|BACKUP|BOOT|OBSERVE|DIAG)$/.exec(response);
    if(match)return MSwitch_Trigger_Text('js_save_lock_'+match[1].toLowerCase(),'Speichern gesperrt. Bitte bis zum Ende warten. Eingaben bleiben erhalten.');
    if (response === 'MSwitch: Konfiguration waehrend der Laufzeitbeobachtung gesperrt.')
        return MSwitch_Trigger_Text('js_diag_blocked_observe','Not saved: Level 8 diagnostics is running. Configuration is locked until the test ends.');
    if (response === 'MSwitch: Diagnose laeuft; Konfiguration und Benutzerzugriff voruebergehend gesperrt.')
        return MSwitch_Trigger_Text('js_diag_blocked_prepare','Not saved: Level 8 diagnostics is checking the configuration. Please wait until the test ends.');
    return '';
}
function MSwitch_Diag_CheckBlocked(response) {
    if (MSwitch_Diag_BlockText(response)) throw new Error(String(response).trim());
}
function MSwitch_Diag_ShowBlocked(error, id) {
    var text = MSwitch_Diag_BlockText(error);
    if (!text) return false;
    if(String(error.message||error).startsWith('MSW_SAVE_LOCK_'))window.dispatchEvent(new CustomEvent('mswSaveLocked',{detail:String(error.message||error)}));
    MSwitch_UI_Feedback(id,text,'warning',14000);
    return true;
}
function MSwitch_EventSave_Status(key, fallback, error) {
    MSwitch_UI_Feedback('msw-eventsave-status',key ? MSwitch_Trigger_Text(key,fallback) : '',
        error ? 'error' : 'pending',error ? 9000 : 0);
}
async function MSwitch_SaveReadHtml(url) {
    const ctrl=new AbortController(),timer=setTimeout(()=>ctrl.abort(),20000);
    try {
        const res=await window.MSwitchTransport.request(url,{credentials:'same-origin',cache:'no-store',signal:ctrl.signal});
        if(!res.ok)throw Error('HTTP '+res.status);
        return await res.text();
    } finally {clearTimeout(timer);}
}
function MSwitch_EventSave_Change(wanted) {
    if (mswSectionBusy || mswSectionPending) { MSwitch_EventSave_Sync(MSwitch_EventSave_State(document)); MSwitch_Section_Wait(); return; }
    var previous = MSwitch_EventSave_State(document);
    var checkbox = document.getElementById('eventsave');
    var header = document.getElementById('msw-header-eventsave');
    if (!previous || mswEventSaveBusy || (checkbox && checkbox.disabled) || wanted === previous) {
        if (previous) MSwitch_EventSave_Sync(previous);
        return;
    }
    if (mswTriggerBusy || mswTriggerPendingRefresh) {
        MSwitch_EventSave_Sync(previous);
        MSwitch_EventSave_Status('js_eventsave_wait','Please wait for the trigger settings to finish.',true);
        return;
    }
    // Bis zur Bestaetigung den zuletzt bekannten Zustand beibehalten, insbesondere beim Abschalten.
    MSwitch_EventSave_Sync(previous);
    MSwitch_LiveEventInvalidate();
    mswEventSaveBusy = true;
    if (checkbox) checkbox.disabled = true;
    if (header) { header.disabled = true; header.setAttribute('aria-busy','true'); }
    MSwitch_EventSave_Status('js_eventsave_pending','Saving event storage setting…',false);
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+devicename+' mswRecordEvents '+wanted);
    url.searchParams.set('XHR','1');
    return MSwitch_SaveRequest(url,'storage',doc=>doc.getElementById('MSwitchWebTR')?.getAttribute('nm')===devicename&&MSwitch_EventSave_State(doc)===wanted).then(function (response) {
        MSwitch_Diag_CheckBlocked(response);
        if (response.trim() !== '') throw new Error('Unexpected command response');
        var detailURL = new URL(location.pathname,location.href);
        detailURL.searchParams.set('detail',devicename);
        return MSwitch_SaveReadHtml(detailURL.href);
    }).then(function (html) {
        var fresh = new DOMParser().parseFromString(html,'text/html');
        var root = fresh.getElementById('msw-modern-root');
        var eventForm = fresh.getElementById('MSwitchWebTR');
        if ((!root || root.getAttribute('data-msw-device') !== devicename) &&
            (!eventForm || eventForm.getAttribute('nm') !== devicename)) throw new Error('MSwitch detail missing');
        var actual = MSwitch_EventSave_State(fresh);
        if (actual !== wanted) throw Object.assign(Error('MSW_STORAGE_MISMATCH'),{mswDiff:[['Trigger_log',wanted,actual]]});
        MSwitch_EventSave_Sync(actual);
        if (actual === 'on') MSwitch_LiveEventSchedule();
        MSwitch_EventSave_Status(null,'',false);
    }).catch(function (error) {
        MSwitch_EventSave_Sync(previous);
        if (MSwitch_Diag_ShowBlocked(error,'msw-eventsave-status')) return;
        if(!error.mswReason)MSwitch_SaveNotice('refresh',error,false);
        if(error.mswReason)MSwitch_UI_Feedback('msw-eventsave-status',error.mswReason,'error',12000);
        else MSwitch_EventSave_Status('js_eventsave_failed','Event storage setting could not be confirmed. Please check or retry.',true);
    }).finally(function () {
        mswEventSaveBusy = false;
        if (checkbox) checkbox.disabled = false;
        if (header) { header.disabled = false; header.removeAttribute('aria-busy'); }
    });
}
$(document).on('change', '#eventsave', function () {
    MSwitch_EventSave_Change(this.checked ? 'on' : 'off');
});
$(document).on('click', '#msw-header-eventsave', function (event) {
    event.preventDefault();
    MSwitch_EventSave_Change('off');
});

// Textfeldhöhe über die vorhandene Größenangabe anpassen.
$(document).on('click', '#aw_little', function () {
    if (debug == 'on') {
        console.debug('#aw_little')
    };
    var sel = document.getElementById('textfie').innerHTML;
    var show = document.getElementById('textfie2');
    var2 = "size=\"6\"";
    var result = sel.replace(/size=\"15\"/g, var2);
    document.getElementById('textfie').innerHTML = result;
});

// Gespeicherte Events asynchron loeschen. Live-Monitor, Pause, Auswahl und offene Kacheln bleiben erhalten.
// Die vorhandene Set-Routine erstellt weiterhin Undo und aendert keine Datenstruktur.
$(document).on('click', '#aw_md20', async function (event) {
    event.preventDefault();
    var button = this;
    if (button.disabled || button.dataset.mswBusy === '1') return;
    if (mswSectionBusy || mswSectionPending) { MSwitch_Section_Wait(); return; }
    if (mswEventAddBusy || mswEventAddPendingRefresh) { MSwitch_EventAdd_Wait(); return; }
    if (!(await MSwitch_Dialog.ask(MSwitch_Trigger_Text('js_eventdelete_confirm','Delete the saved event list?'),{titleKey:'dialog_delete_events',actionKey:'dialog_delete',tone:'danger'}))) return;
    if (!button.isConnected || button.disabled || button.dataset.mswBusy === '1' || mswSectionBusy || mswSectionPending || mswEventAddBusy || mswEventAddPendingRefresh) return;
    function result(key, fallback, color) {
        var tone = color === '#26834a' ? 'success' : color === '#c43d3d' ? 'error' : color ? 'warning' : 'pending';
        MSwitch_UI_Feedback('msw-event-delete-status',MSwitch_Trigger_Text(key,fallback),
            tone,tone === 'success' ? 3500 : tone === 'pending' ? 0 : 9000);
    }
    button.dataset.mswBusy = '1';
    button.disabled = true;
    button.setAttribute('aria-busy','true');
    MSwitch_LiveEventInvalidate();
    result('js_eventdelete_pending','Deleting saved events…');
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+devicename+' del_trigger ajax');
    url.searchParams.set('XHR','1');
    MSwitch_SaveRequest(url,'clear').then(function (response) {
        MSwitch_Diag_CheckBlocked(response);
        if (response.trim() !== 'MSW_EVENT_CLEAR_OK') throw new Error('Missing confirmation');
        // Nur gespeicherte Event-Auswahloptionen und Undo-Anzeige nachladen.
        // Keine Ersetzung von Panels oder Monitor-DOM; nicht gespeicherte Auswahl beibehalten.
        var detailURL = new URL(location.pathname,location.href);
        detailURL.searchParams.set('detail',devicename);
        return MSwitch_SaveReadHtml(detailURL.href).then(function (html) {
            var fresh = new DOMParser().parseFromString(html,'text/html');
            var source = fresh.getElementById('MSwitchWebTR');
            if (!source || source.getAttribute('nm') !== devicename) throw new Error('MSwitch detail missing');
            var selector = 'select#trigon,select#trigoff,select#trigcmdon,select#trigcmdoff,select#eventtest,select[id^="ideventNR"],select[id^="checkon"],select[id^="checkoff"]';
            document.querySelectorAll(selector).forEach(function (field) {
                var next = fresh.getElementById(field.id);
                if (!next && field.id.indexOf('ideventNR') === 0) next = fresh.getElementById('ideventNR');
                if (!next || next.tagName !== 'SELECT') return;
                var selected = field.value;
                var previous = field.options[field.selectedIndex];
                var options = Array.from(next.options).map(function (option) { return document.importNode(option,true); });
                var preserve = /^(trigon|trigoff|trigcmdon|trigcmdoff|ideventNR)/.test(field.id);
                if (preserve && previous && !options.some(function (option) { return option.value === selected; })) {
                    options.unshift(document.importNode(previous,true));
                }
                field.replaceChildren.apply(field,options);
                if (options.some(function (option) { return option.value === selected; })) field.value = selected;
            });
            window.MSwitch_UndoReplace(document.getElementById('msw-modern-root'),fresh);
            result('js_eventdelete_success','Saved event list deleted.','#26834a');
        }).catch(function (error) {
            MSwitch_SaveNotice('refresh',error,false);
            result('js_eventdelete_refresh_failed','Saved events deleted; event choices could not be refreshed.','#b36b00');
        });
    }).catch(function (error) {
        if (MSwitch_Diag_ShowBlocked(error,'msw-event-delete-status')) return;
        if(error.mswReason)MSwitch_UI_Feedback('msw-event-delete-status',error.mswReason,'error',12000);
        else result('js_eventdelete_failed','Deletion could not be confirmed. Check before retrying.','#c43d3d');
    }).finally(function () {
        delete button.dataset.mswBusy;
        button.disabled = false;
        button.removeAttribute('aria-busy');
    });
});

// Zwischengespeicherte Gerätebefehle löschen.
$(document).on('click','#del_savecmd',function () {
    if (debug == 'on') {
        console.debug('#del_savecmd')
    };
    var nm = $(t).attr("nm");
    var def = nm + " delcmds ";
    location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
});

// Beide Geraeteauswahlen ueber dieselbe asynchrone Speicherfunktion ausfuehren.
function MSwitch_SaveDeviceSelection(values) {
    var names = Array.isArray(values) ? values.filter(Boolean) : String(values||'').split(',').filter(Boolean);
    return MSwitch_Section_Save('devices','devices '+(names.length ? names.join(',') : 'null'),MSwitch_Section_DeviceNames(names.join(',')));
}
$(document).on('click','#aw_dev',function (event) {
    event.preventDefault();
    return MSwitch_SaveDeviceSelection($('[name=affected_devices]').val());
});
$(document).on('click','#aw_new_dev',function (event) {
    event.preventDefault();
    var select = document.getElementById('affected_third_devices');
    if (!select) return;
    return MSwitch_SaveDeviceSelection(Array.from(select.options).map(function (option) { return option.value; }).filter(Boolean).reverse());
});

// Befehlszweige nach ID filtern.
$("#aw_showid").click(function () {
    if (debug == 'on') {
        console.debug('#aw_show')
    };
    //alert("ok");
    showids = document.getElementById('aw_showid1').value;

    // ID-Filter in einem Cookie speichern.
    var jetzt = new Date();
    var Verfall = 1000 * 60 * 60 * 12;
    var Auszeit = new Date(jetzt.getTime() + Verfall);
    document.cookie = "Mswitch_ids_" + devicename + "=" + showids + "; expires=" + Auszeit.toGMTString() + ";";
    if (showids == "") {
        $("[name=noshow]").css("display", "block");
        return;
    }

    $("[name=noshow]").css("display", "none");
    allids = showids.split(",");
    for (i = 0; i < allids.length; i++) {
        test = "[idnumber=" + allids[i] + "]";
        $(test).css("display", "block");
    }


});

// Auswahl im zusätzlichen Befehlsmenü verarbeiten.

$("#detLink select#moreCmds").change(function () {
    //doDetCmd($(this).find("option:selected").attr("data-cmd"));

    var sel = $(this).find("option:selected").attr("new-cmd");
    execbottomline(sel);
    return;
});

// Manuelle Events ueber die bestehende Set-Routine speichern (V6.3 unveraendert).
// Nur die serverseitigen Event-Optionen nachladen: keine Panels ersetzen,
// keine Auswahl, ungespeicherten Trigger/Zuordnungen oder Monitorzustand verwerfen.
// Nach einem erfolgreichen Set mit fehlgeschlagenem Abruf wird nur der Abruf wiederholt.
var mswEventAddBusy = false;
var mswEventAddPendingRefresh = null;
function MSwitch_EventAdd_Status(key, fallback, tone) {
    MSwitch_UI_Feedback('msw-event-add-status',MSwitch_Trigger_Text(key,fallback),
        tone,tone === 'success' ? 3500 : tone === 'pending' ? 0 : 12000);
}
function MSwitch_EventAdd_Wait() {
    MSwitch_EventAdd_Status('js_eventadd_wait','Please finish the current event operation first.','warning');
}
function MSwitch_EventAdd_RefreshChoices(fresh, expected) {
    var source = fresh.getElementById('MSwitchWebTR');
    if (!source || source.getAttribute('nm') !== devicename) throw new Error('MSwitch detail missing');
    var selector = 'select#trigon,select#trigoff,select#trigcmdon,select#trigcmdoff,select#eventtest,select[id^="ideventNR"],select[id^="checkon"],select[id^="checkoff"]';
    var fields = Array.from(document.querySelectorAll(selector));
    var plans = [];
    var confirmed = false;
    fields.forEach(function (field) {
        // Neue, bisher nur lokal vorhandene Verteilerzeilen aus der Servervorlage versorgen.
        var distributor = field.id.indexOf('ideventNR') === 0;
        var next = fresh.getElementById(field.id);
        if (!next && distributor) next = fresh.getElementById('ideventNR');
        var required = distributor || /^(trigon|trigoff|trigcmdon|trigcmdoff|eventtest)$/.test(field.id);
        if (!next || next.tagName !== 'SELECT') {
            if (required) throw new Error('Event choices missing: '+field.id);
            return;
        }
        var remote = Array.from(next.options);
        if (required) {
            // Der Set-Befehl liefert keinen Rueckgabewert; die neuen Optionen bestaetigen den Inhalt.
            if (!expected.every(function (value) {
                return remote.some(function (option) { return option.value === value || option.value === value.trimEnd(); });
            })) throw new Error('Event not present in '+field.id);
            confirmed = true;
        }
        var previous = field.options[field.selectedIndex];
        var selected = field.value;
        var options = remote.map(function (option) { return document.importNode(option,true); });
        // Auch noch nicht gespeicherte oder selbst ergaenzte Auswahlen erhalten.
        if (previous && !options.some(function (option) { return option.value === selected; })) {
            options.unshift(document.importNode(previous,true));
        }
        plans.push({field:field,options:options,selected:selected,hadSelection:!!previous});
    });
    if (!confirmed) throw new Error('No event choices found');
    // Erst nach vollstaendiger Pruefung die echten Selects aktualisieren; Handler bleiben bestehen.
    plans.forEach(function (plan) {
        plan.field.replaceChildren.apply(plan.field,plan.options);
        if (plan.hadSelection) plan.field.value = plan.selected;
        else plan.field.selectedIndex = -1;
    });
    window.MSwitch_UndoReplace(document.getElementById('msw-modern-root'),fresh);
    var section = document.querySelector('details[data-msw-view-key="trigger-1"]');
    var nextSection = fresh.querySelector('details[data-msw-view-key="trigger-1"]');
    if (section && nextSection) section.setAttribute('data-msw-configured',nextSection.getAttribute('data-msw-configured'));
}
$(document).on('click', '#aw_addevent', function (click) {
    click.preventDefault();
    var button = this;
    var field = document.getElementById('add_event');
    var clear = document.getElementById('aw_md20');
    if (!field || button.disabled || mswEventAddBusy) return;
    if (mswSectionBusy || mswSectionPending) { MSwitch_Section_Wait(); return; }
    if (mswTriggerBusy || mswTriggerPendingRefresh || mswEventSaveBusy ||
        (clear && clear.dataset.mswBusy === '1')) {
        MSwitch_EventAdd_Wait();
        return;
    }
    var pending = mswEventAddPendingRefresh;
    var entered = pending ? pending.entered : field.value;
    if (!entered || !entered.trim()) return;
    // Das bisherige Set-Format (Leerzeichen, | und kommagetrennte Events) beibehalten.
    var encoded = entered.replace(/ /g,'[sp]').replace(/\|/g,'[bs]');
    var expected = pending ? pending.expected : encoded.replace(/\[sp\]/g,' ').replace(/\[bs\]/g,'|').split(',').filter(Boolean);
    if (!expected.length) return;
    // Semikolons fuer den FHEM-Befehlsparser als Literal escapen, nicht als Befehlstrenner.
    encoded = encoded.replace(/;/g,';;');
    mswEventAddBusy = true;
    button.disabled = true;
    button.setAttribute('aria-busy','true');
    MSwitch_EventAdd_Status('js_eventadd_pending','Adding event and updating event choices…','pending');
    function refresh() {
        var url = new URL(location.pathname,location.href);
        url.searchParams.set('detail',devicename);
        return MSwitch_SaveReadHtml(url.href).then(function (html) {
            var fresh = new DOMParser().parseFromString(html,'text/html');
            MSwitch_EventAdd_RefreshChoices(fresh,expected);
            MSwitch_EditRefreshOK('event');
            mswEventAddPendingRefresh = null;
            // Zwischenzeitlich neu eingegebenes bzw. aus dem Monitor uebertragenes Event behalten.
            if (field.value === entered) {
                field.value = '';
                if (window.MSwitch_Modern_DirtySaved) window.MSwitch_Modern_DirtySaved(['trigger-1']);
            }
            MSwitch_EventAdd_Status('js_eventadd_success','Event added. Event choices updated.','success');
        }).catch(function (error) { error.refreshScope='event';MSwitch_SaveNotice('refresh',error,false);
            MSwitch_EventAdd_Status('js_eventadd_refresh_failed','Event command accepted, but event choices could not be refreshed. Click Add event again to retry only the refresh.','warning');
        });
    }
    var operation;
    if (pending) {
        operation = refresh();
    } else {
        var url = new URL(location.pathname,location.href);
        url.searchParams.set('cmd','set '+devicename+' addevent '+encoded);
        url.searchParams.set('XHR','1');
        operation = MSwitch_SaveRequest(url,'event',doc=>{MSwitch_EventAdd_RefreshChoices(doc,expected);return true;}).then(function (response) {
            MSwitch_Diag_CheckBlocked(response);
            if (response.trim() !== '') throw new Error('Unexpected command response');
            mswEventAddPendingRefresh = {entered:entered,expected:expected};
            return refresh();
        }).catch(function (error) {
            if (MSwitch_Diag_ShowBlocked(error,'msw-event-add-status')) return;
            if(error.mswReason)MSwitch_UI_Feedback('msw-event-add-status',error.mswReason,'error',12000);
            else MSwitch_EventAdd_Status('js_eventadd_failed','Adding the event could not be confirmed. Check before retrying.','error');
        });
    }
    return operation.finally(function () {
        mswEventAddBusy = false;
        button.disabled = false;
        button.removeAttribute('aria-busy');
    });
});

// MSW_SECTION_AJAX: V6.3, vorhandene Set-Befehle, kein Seitenwechsel.
// Nur vom Server bestaetigte Daten und betroffene Formularbereiche aktualisieren.
var mswSectionBusy = false, mswSectionPending = null;
function MSwitch_Section_Wait() {
    MSwitch_UI_Feedback('msw-section-wait-status',MSwitch_Trigger_Text('js_section_wait','Please finish the current save or refresh first.'),'warning',7000);
}
function MSwitch_Section_Conflict(ignoreUndo) {
    var clear = document.getElementById('aw_md20');
    return (!ignoreUndo && (mswUndoBusy || mswUndoRefreshPending)) || mswSectionBusy || mswSectionPending || mswTriggerBusy || mswTriggerPendingRefresh ||
        mswEventSaveBusy || mswEventAddBusy || mswEventAddPendingRefresh ||
        (clear && clear.dataset.mswBusy === '1') || (typeof formsubmit === 'function' && formsubmit.busy);
}
// Identische V6.3-Reihenfolge wie das bisher serverseitig generierte JavaScript.
// Die Liste der Zweige stammt jetzt aus dem aktuellen DOM, nicht vom Seitenaufruf.
// Ausgangsstand gehört zu den angezeigten Feldern, nicht zur letzten GET-Antwort.
// Eine Quittung aktualisiert nur den tatsächlich geschriebenen Teil.
function MSwitch_EditRead(root=document.getElementById('msw-modern-root')){
    if(!root?.dataset.mswEditState)throw Error('MSW_BASE_INVALID');
    return JSON.parse(root.dataset.mswEditState);
}
function MSwitch_EditAdopt(fresh,keys){
    const root=document.getElementById('msw-modern-root'),state=MSwitch_EditRead(root),next=MSwitch_EditRead(fresh);
    for(const key of keys)state[key]=next[key];
    root.dataset.mswEditState=JSON.stringify(state);
}
function MSwitch_EditReceipt(text,id,root=document.getElementById('msw-modern-root')){
    if(!text.startsWith('MSW_SAVED '))return text;
    const ack=JSON.parse(text.slice(10));
    if(ack.id!==id||typeof ack.result!=='string'||!ack.state)throw Error('MSW_BASE_INVALID');
    const state=MSwitch_EditRead(root);
    if(ack.state.rows)ack.state.rows=Object.assign({},state.rows,ack.state.rows);
    root.dataset.mswEditState=JSON.stringify(Object.assign(state,ack.state));
    return ack.result;
}
function MSwitch_EditBase(command,snapshots,root){
    const op=command.split(' ')[2];
    const fields={
        detailsrawsingle:['layout','rows'],detailsrawall:['layout','rows'],
        set_trigger_ajax:['trigger','source','detail','route','events','record'],
        trigger:['detail'],setbridge:['route','layout'],devices:['layout','rows','route'],
        del_trigger:['events','detail','route'],addevent:['source'],mswRecordEvents:['record'],
        sort_device:['sort','layout'],logging:['logging']
    }[op];
    if(!fields)return '';
    const state=MSwitch_EditRead(root),base={};
    for(const key of fields)base[key]=state[key];
    if(snapshots){
        base.rows={};
        for(const [el] of snapshots){
            const key=el.mswIdProof?.entry[0];
            if(!key||!state.rows?.[key])throw Error('MSW_BASE_INVALID');
            base.rows[key]=state.rows[key];
        }
    }
    return JSON.stringify(base);
}
function MSwitch_EditRefreshOK(scope,doc=document){
    const box=doc.getElementById('msw-save-diagnostic');
    if(box?.dataset.refreshScope===scope)box.remove();
}


function MSwitch_EditBranchSelected(base,singleBranch){
    const key=base.id.slice(0,-5);
    if(singleBranch)return key===singleBranch;
    return typeof base.mswLiveSnapshot==='function' ? base.mswLiveSnapshot()!==base.mswLiveBaseline :
        base.value!=='empty' && generatesaved(key)!==base.value;
}
function MSwitch_SerializeBranches(singleBranch,selected=new Set()) {
    var result = '';
    Array.from(document.querySelectorAll('#msw-modern-root .msw-modern-actions input[id$="-SAVE"]')).forEach(function (base) {
        var key = base.id.slice(0,-5);
        if(!MSwitch_EditBranchSelected(base,singleBranch))return;
        selected.add(base);
        function value(name) { return String($(document.getElementsByName(name+key)).val()); }
        function checked(name) { return $(document.getElementsByName(name+key)).prop('checked') ? '1' : '0'; }
        var first = [value('cmdon'),value('cmdoff'),value('cmdonopt'),value('cmdoffopt')].join('#[NF]')+'#[NF]';
        const row=base.closest('[idnumber]');
        const choice=row?.querySelector("select[name^='idreihe']");
        const original=row?.getAttribute('idnumber') ?? '';
        const id=choice ? choice.value : original;
        base.mswIdProof={row,choice,id,entry:[value('devicename'),original,choice?.mswChosenID??'']};
        result += value('devicename')+'#[DN]'+first;
        result = result.replace(/\|/g,'#[SR]');
        result += [value('onatdelay'),value('offatdelay'),value('timesetoff'),value('timeseton'),
            value('conditionon').replace(/\|/g,'(DAYS)'),value('conditionoff').replace(/\|/g,'(DAYS)'),
            value('repeatcount'),value('repeattime'),value('reihe'),id,value('cmdcomment'),
            checked('exit1'),checked('exit2'),value('showreihe'),'0',checked('repeatcond'),
            value('countdownon'),value('countdownoff')].join('#[NF]')+'#[DN]';
    });
    return result;
}
// Nur die Initialisierung der neu geladenen Zweige aus teststart wiederholen;
// kein erneutes teststart, da dieses den Eventmonitor und globale UI-Daten leert.
function MSwitch_Init_RefreshedBranches() {
    var branchArea = document.querySelector('#msw-modern-root .msw-modern-actions');
    if (!branchArea) throw new Error('Branches missing');
    globaldetails2 = 'start';
    branchArea.querySelectorAll('input[id$="-SAVE"]').forEach(function (base) {
        var key = base.id.slice(0,-5);
        if (key.indexOf('FreeCmd-AbsCmd') === 0) return;
        ['on','off'].forEach(function (direction) {
            var command = document.getElementById(key+'_'+direction);
            var options = document.getElementById('cmdset'+direction+key);
            if (command && options) activate(command.value,key+'_'+direction+'_sel',options.value,
                'cmd'+direction+'opt'+key+'1');
        });
    });
    randomdev = Array.from(document.getElementsByClassName('randomidclass')).map(function (el) { return el.id; });
    globaldetails2 = 'undefined';
    Array.from(document.getElementsByClassName('devdetails2')).forEach(function (el) { globaldetails2 += el.value; });
    if (typeof FW_replaceWidgets === 'function') FW_replaceWidgets($(branchArea));
    EXEC1 = branchArea.querySelector('input[id$="-SAVE"]') ? '1' : '0';
    var activeFilter = document.getElementById('aw_showid');
    if (activeFilter) $(activeFilter).off('click.mswReload').on('click.mswReload',function () {
        var input = document.getElementById('aw_showid1');
        if (input) {
            var wanted = input.value.split(',');
            branchArea.querySelectorAll('[name="noshow"]').forEach(function (row) {
                row.style.display = !input.value || wanted.includes(row.getAttribute('idnumber')) ? 'block' : 'none';
            });
        }
    });
}
function MSwitch_Section_DeviceNames(value) {
    return Array.from(new Set(String(value||'').split(',').filter(function (name) {
        return name && name !== 'no_device' && name !== 'null';
    }).map(function (name) { return name.replace(/-AbsCmd[0-9]+$/,''); }))).sort();
}
function MSwitch_Section_Verify(fresh, kind, expected) {
    var saved = JSON.parse(fresh.getAttribute('data-msw-saved-config')||'null');
    if (!saved) throw new Error('Saved configuration missing');
    const keys=kind==='devices'||kind==='distributor'?[kind]:['trigger_on','trigger_off','trigger_cmd_on','trigger_cmd_off'];
    const diff=[];
    for(const [i,key] of keys.entries()){
        const want=kind==='devices'?JSON.stringify(expected):kind==='distributor'?expected:expected[i];
        const got=kind==='devices'?JSON.stringify(MSwitch_Section_DeviceNames(saved.devices)):String(saved[key]??'');
        if(want!==got)diff.push([key,want,got]);
    }
    if(diff.length)throw Object.assign(Error('MSW_SECTION_MISMATCH'),{mswDiff:diff});
    return true;
}
function MSwitch_Section_Save(kind, command, expected) {
    var root = document.getElementById('msw-modern-root');
    if (!root || typeof window.MSwitch_Modern_RefreshSavedPanels !== 'function') {
        MSwitch_UI_Feedback('msw-section-status',MSwitch_Trigger_Text('js_section_unavailable','Please open the updated MSwitch detail view.'),'error',10000);
        return;
    }
    if (MSwitch_Section_Conflict()) { MSwitch_Section_Wait(); return; }
    var dirty = window.MSwitch_Modern_DirtyGroups ? window.MSwitch_Modern_DirtyGroups() : [];
    // Die Geraeteverwaltung aendert den Bestand und die ID-Auswahl. Nicht gespeicherte
    // Zweige/Verteiler zuerst speichern; niemals stillschweigend verwerfen.
    if (kind === 'devices' && dirty.some(function (key) { return key === 'branches' || key === 'distributor'; })) {
        MSwitch_UI_Feedback('msw-section-status',MSwitch_Trigger_Text('js_section_devices_dirty','Save pending command branches and event routes before changing devices.'),'warning',12000);
        return;
    }
    var keys = kind === 'devices' ? ['devices','branches','distributor'] : [kind];
    var locked = keys.map(function (key) {
        return root.querySelector('details[data-msw-view-key="'+key+'"]');
    }).filter(Boolean).map(function (node) {return {node:node,inert:node.inert};});
    function setLocked(on) {
        locked.forEach(function (entry) {
            entry.node.inert = on || entry.inert;
            if (on) entry.node.setAttribute('aria-busy','true'); else entry.node.removeAttribute('aria-busy');
        });
    }
    function feedback(key,fallback,tone,timeout) {
        MSwitch_UI_Feedback('msw-section-status',MSwitch_Trigger_Text(key,fallback),tone,timeout);
    }
    function refresh() {
        mswSectionBusy = true;
        feedback('js_section_refreshing','Saved — refreshing dependent data…','pending',0);
        var url = new URL(location.pathname,location.href);
        url.searchParams.set('detail',devicename);
        return MSwitch_SaveReadHtml(url.href).then(function (html) {
            var fresh = new DOMParser().parseFromString(html,'text/html').getElementById('msw-modern-root');
            if (!fresh || fresh.getAttribute('data-msw-device') !== devicename ||
                !MSwitch_Section_Verify(fresh,kind,expected)) throw new Error('Saved configuration not confirmed');
            window.MSwitch_Modern_RefreshSavedPanels(fresh,kind);
            MSwitch_EditAdopt(fresh,kind==='devices'?['layout','rows','route']:kind==='distributor'?['route']:['detail']);
            MSwitch_EditRefreshOK('section');
            mswSectionPending = null;
            setLocked(false);
            feedback('js_section_success','Saved. Dependent data updated.','success',3500);
        }).catch(function (error) { error.refreshScope='section';MSwitch_SaveNotice('refresh',error,false);
            // Der Set-Befehl wird NICHT erneut gesendet. Abhaengige Karten bleiben
            // solange gesperrt, bis der Serverstand geladen und initialisiert ist.
            if(error.mswDiff)MSwitch_UI_Feedback('msw-section-status',error.mswReason,'error',0);
            else feedback('js_section_refresh_failed','Save command accepted, but refresh failed. Retry refresh only.','warning',0);
            var toast = document.getElementById('msw-section-status');
            if (toast) {
                var retry = document.createElement('button');
                retry.type = 'button';retry.classList.add('msw-modern-control');
                retry.textContent = MSwitch_Trigger_Text('trigger_refresh_retry','Retry refresh');
                retry.style.cssText = 'display:block;margin-top:8px;pointer-events:auto';
                retry.addEventListener('click',function () { if (!mswSectionBusy && mswSectionPending) refresh(); });
                toast.appendChild(retry);
            }
        }).finally(function () { mswSectionBusy = false; });
    }
    mswSectionBusy = true;
    setLocked(true);
    feedback('js_section_saving','Saving…','pending',0);
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+devicename+' '+command.replace(/;/g,';;'));
    url.searchParams.set('XHR','1');
    return MSwitch_SaveRequest(url,'section',doc=>{var root=doc.getElementById('msw-modern-root');return root?.getAttribute('data-msw-device')===devicename&&MSwitch_Section_Verify(root,kind,expected);}).then(function (response) {
        MSwitch_Diag_CheckBlocked(response);
        if (response.trim() !== '') throw new Error('Unexpected command response');
        mswSectionPending = kind;
        return refresh();
    }).catch(function (error) {
        setLocked(false);
        if(error.reviewStop){MSwitch_UI_Feedback('msw-section-status',error.message,'warning',8000);return;}
        if (MSwitch_Diag_ShowBlocked(error,'msw-section-status')) return;
        if(error.mswReason)return MSwitch_UI_Feedback('msw-section-status',error.mswReason,'error',12000);
        feedback('js_section_failed','Saving could not be confirmed. Check before retrying.','error',10000);
    }).finally(function () { mswSectionBusy = false; });
}

// Timer und Trigger speichern.
// MSW_TRIGGER_AJAX: Trigger-Konfiguration ohne sichtbaren Seitenneuaufbau.
var mswTriggerDependencyBaseline, mswTriggerSavedSource, mswTriggerBusy = false;
var mswTriggerPendingRefresh = null;
// MSwitch AJAX v2. Exactly one write, then read-only reconciliation.
window.MSwitch_SaveClient=2;
window.MSwitch_ClientBuild='20261230f';
function MSwitch_SaveNotice(op,err,verified){
    if(MSwitch_Diag_BlockText(err)) return;
    var box=document.getElementById('msw-save-diagnostic')||document.createElement('div');
    box.id='msw-save-diagnostic';
    box.style.cssText='position:fixed;bottom:1em;left:3%;max-width:90%;max-height:45vh;overflow:auto;background:#fff;color:#222;border:2px solid #ad5900;padding:12px;z-index:99999;overflow-wrap:anywhere';
    box.setAttribute('role','alert');
    var tr=MSwitch_Trigger_Text;
    const msg=String(err.message||err);
    const diff=err.mswDiff||[];
    const undo=/^Undo:/i.test(msg);
    const category=undo?(/Historie|Stand geändert|Unterbrochene/i.test(msg)?'MSW_UNDO_CONFLICT':/Zweig|Datenstruktur|Felder|Konfigurationsformat/i.test(msg)?'MSW_UNDO_STRUCTURE':
        /Paket|verfügbar/i.test(msg)?'MSW_UNDO_MODULE':
        /Prüfsumme|Format|unvollständig|Transaktion/i.test(msg)?'MSW_UNDO_DATA':'MSW_UNDO_STORAGE'):
        /^MSwitch: Datenstruktur/.test(msg)?'MSW_DEVICE_STRUCTURE':'';
    const code=category||(msg.match(/MSW_[A-Z_]+|HTTP [0-9]{3}|JS\/Perl version|HTML response|empty response|AbortError|Failed to fetch/i)||[''])[0];
    const fields=diff.map(row=>row[0]).filter(key=>/^(device|time_[1-5]|condition|Whitelist|trigger_(cmd_)?(on|off)|devices|distributor|Trigger_log)$/.test(key));
    const reason=/^MSW_SAVE_ERROR:\s*(Gesperrter Bereich|Diagnose aktiv|Stand geändert|Prüfung fehlgeschlagen|Einstellung geändert|storage verification failed|Zugriff verweigert)/.exec(msg);
    const help={
        MSW_EDIT_CONFLICT:'edit_conflict',MSW_BASE_INVALID:'base_invalid',MSW_ID_INVALID:'id_invalid',MSW_ID_REQUEST:'id_request',MSW_ID_STALE:'id_stale',
        MSW_ID_UNCONFIRMED:'id_unconfirmed',MSW_BRANCH_STRUCTURE:'branch_structure',
        MSW_DEVICE_STRUCTURE:'device_structure',MSW_UNDO_STRUCTURE:'undo_structure',
        MSW_UNDO_CONFLICT:'undo_conflict',MSW_UNDO_MODULE:'undo_module',MSW_UNDO_DATA:'undo_data',MSW_UNDO_STORAGE:'undo_storage'
    };
    const why=help[code]?tr('js_save_'+help[code],code):
        /MSW_SAVE_ERROR: (unknown branch|branch missing|invalid record|invalid fields)/.test(msg)?tr('js_save_branch','Befehlszweig prüfen'):
        /MSW_SAVE_ERROR: (invalid storage|storage verification failed)/.test(msg)?tr('js_save_storage','Gespeicherte Daten prüfen'):
        /MSW_SAVE_ERROR: invalid request/.test(msg)?tr('js_save_request','Unvollständige Anfrage'):
        reason?reason[1]:diff.length?tr('js_save_diff','Abweichende Felder')+' · '+fields.join(', '):
        /version|Unknown argument|Unknown command/i.test(msg)?tr('js_save_version','JavaScript und Perl prüfen'):
        /HTTP 41[34]/.test(msg)?tr('js_save_size','Anfrage zu groß'):
        /HTTP 4(00|01|03)|csrf|permission|not authorized/i.test(msg)?tr('js_save_auth','Sitzung und Rechte prüfen'):
        /MSW_TRIGGER_INVALID/.test(msg)?tr('js_save_invalid','Ungültige Triggerdaten'):
        /MISMATCH/.test(msg)?tr('js_save_diff','Abweichende Werte'):
        /fetch|network|abort|timeout/i.test(msg)?tr('js_save_net','Zeitlimit oder Verbindung'):
        /HTTP 5/.test(msg)?tr('js_save_http','Serverfehler'):
        /HTML response/.test(msg)?tr('js_save_html','HTML statt Bestätigung'):
        /MSW_NO_RECEIPT/.test(msg)?tr('js_save_receipt','Bestätigung fehlt'):
        tr('js_save_reply','Unerwartete Antwort');
    const headline=verified?tr('js_save_recovered','Nachträglich bestätigt'):
        op==='refresh'&&!diff.length?tr('js_save_refresh','Ansicht konnte nicht aktualisiert werden'):tr('js_save_check','Gespeicherte Werte prüfen');
    err.mswReason=headline+' · '+why+(code?' ('+code+')':'');
    if(code==='MSW_EDIT_CONFLICT'||code==='MSW_BASE_INVALID')err.mswReason=why+' ('+code+')';
    box.dataset.refreshScope=err.refreshScope||'';
    box.textContent=err.mswReason;
    if(diff.length){
        const local=document.createElement('pre');
        local.style.cssText='white-space:pre-wrap;overflow-wrap:anywhere;max-height:12em;overflow:auto';
        local.textContent=diff.map(([k,a,b])=>k+'\n'+tr('js_save_want','Soll')+' '+JSON.stringify(a)+'\n'+tr('js_save_got','Ist')+' '+JSON.stringify(b)).join('\n');
        box.append(local);
    }
    var details=document.createElement('details'),title=document.createElement('summary'),area=document.createElement('textarea');
    title.textContent=tr('js_save_report','Supportdetails ohne Feldwerte');
    area.readOnly=true;area.rows=5;area.style.width='100%';
    area.value=[new Date().toISOString(),'MSwitch AJAX '+(window.MSwitch_SaveProtocol||'?')+' · '+op,
        'JS '+window.MSwitch_ClientBuild+' / Perl-Build '+window.MSwitch_ServerBuild,
        err.mswReason,err.mswCheckCode||'',err.mswStage||'',
        'Code '+(code||'MSW_REPLY_UNKNOWN')].filter(Boolean).join('\n');
    details.append(title,area);
    var copy=document.createElement('button');copy.type='button';copy.textContent=tr('js_save_copy','Details kopieren');
    copy.onclick=async function(){
        area.select();
        try{await navigator.clipboard.writeText(area.value)}
        catch(e){try{if(!document.execCommand('copy'))return}catch(ignore){return}}
        copy.textContent=tr('js_save_copied','Kopiert');
    };
    details.append(copy);
    var close=document.createElement('button');close.type='button';close.textContent='×';close.onclick=()=>box.remove();
    [copy,close].forEach(function(btn){btn.style.cssText='font:inherit;font-weight:400;line-height:1.3;min-height:34px;padding:6px 10px;border:1px solid #aeb8a9;border-radius:5px;color:inherit;background:#f4f6ed;cursor:pointer';});
    box.append(' ',close,details);document.body.append(box);
}
async function MSwitch_SaveRequest(url,op,verify,snapshots){
    const review=['branch','section','trigger'].includes(op);
    let decision='',accepted=[],notice='',stage='POST',http=0,replyKind='-';
    function updateReview(){
        if(notice)MSwitch_UI_Feedback('msw-review-status',notice,notice.startsWith('HINWEIS')?'info':'warning',12000);
        for(const f of accepted){
            if(op==='trigger'){
                const match=/^\.Trigger_time_([1-5])$/.exec(f.branch);
                const input=match&&document.getElementById(['','timeon','timeoff','timeononly','timeoffonly','timeonoffonly'][+match[1]]);
                if(input)input.value=f.after.replaceAll('#[dp]',':').replaceAll('[NEXTTIMER]','␔');
                continue;
            }
            const s=snapshots?.find(x=>x[1]===f.branch);
            if(!s||!s[0].isConnected||generatesaved(s[1])!==s[2]||(s[0].mswLiveSnapshot&&s[0].mswLiveSnapshot()!==s[3]))continue;
            const key=['','cmdon','cmdoff','cmdonopt','cmdoffopt','onatdelay','offatdelay','timeseton','timesetoff','conditionon','conditionoff','repeatcount','repeattime'][+f.col];
            const el=document.getElementsByName(key+f.branch)[0];
            if(!el)continue;
            el.value=String(f.after).replaceAll('#[sp]',' ').replaceAll('#[dp]',':').replaceAll('#[EK1]','(').replaceAll('#[EK2]',')').replaceAll('#[SR]','|').replaceAll('(DAYS)','|');
            s[2]=generatesaved(s[1]);s[3]=s[0].mswLiveSnapshot?.();
        }
    }
    document.getElementById('msw-save-diagnostic')?.remove();
    var cmd=url.searchParams.get('cmd'),name=cmd.split(' ')[1],id=Date.now().toString(36)+Math.random().toString(36).slice(2);
    let editBase='';
    async function post(command,write){
        var body=new URLSearchParams(url.searchParams);
        body.set('cmd',command);
        if(!write)body.delete('mswBranchIds');
        if(write)body.set('mswRequest',id);
        if(write&&editBase)body.set('mswBase',editBase);
        if(write&&review){body.set('mswReview','1');if(decision)body.set('mswDecision',decision)}
        var ctrl=new AbortController(),timer=setTimeout(()=>ctrl.abort(),20000);
        try{
            var r=await window.MSwitchTransport.request(url.pathname,{method:'POST',body,signal:ctrl.signal,credentials:'same-origin',cache:'no-store'});
            if(write)http=r.status;
            if(!r.ok)throw Error('HTTP '+r.status);
            var text=(await r.text()).trim();
            if(write)replyKind=!text?'empty':text.startsWith('<')?'HTML':text.startsWith('{')?'JSON':text.startsWith('MSW_')?'MSwitch':'text';
            if(/^\s*</.test(text))throw Error('HTML response');
            MSwitch_Diag_CheckBlocked(text);
            if(/^MSW_(?:EDIT_CONFLICT|BASE_INVALID)$/.test(text))throw Error(text);
            return MSwitch_EditReceipt(text,id);
        }finally{clearTimeout(timer);}
    }
    function valid(t){
        if(op==='sort'){try{var o=JSON.parse(t);return o.device===name&&o.mode===cmd.split(' ')[3]&&typeof o.order==='string';}catch(e){return false;}}
        if(op==='config')return /^MSW_CONFIG_OK:[^\s<>]+$/.test(t);
        return t===({help:'MSW_WRITE_OK',logging:'MSW_WRITE_OK',branch:'MSW_SAVE_OK',trigger:'MSW_TRIGGER_OK',clear:'MSW_EVENT_CLEAR_OK'}[op]||'');
    }
    try{
        if(window.MSwitch_SaveProtocol!==2||window.MSwitch_ClientBuild!==window.MSwitch_ServerBuild)throw Error('JS/Perl version');
        editBase=MSwitch_EditBase(cmd,snapshots);
        var reply=await post(cmd,true);
        if(review && reply.startsWith('MSW_REVIEW ')){
            const data=JSON.parse(reply.slice(11));
            let picks=[];
            if(data.fixes.length||data.lines.some(x=>x.startsWith('FEHLER'))){
                try{const m=await import(FW_root+'/pgm2/MSwitch_Diagnose.js?v=20261230f');picks=await m.reviewSave(data)}catch(e){throw Object.assign(Error(data.labels[6]),{reviewStop:true})}
                if(picks===null)throw Object.assign(Error(data.labels[6]),{reviewStop:true});
            }else notice=data.lines.map(x=>x.replace(' | MSW_INPUT_1542 | ',' · ')).join('\n');
            if(snapshots?.some(s=>!s[0].isConnected||generatesaved(s[1])!==s[2]||(s[0].mswLiveSnapshot&&s[0].mswLiveSnapshot()!==s[3])))throw Object.assign(Error(data.labels[7]),{reviewStop:true});
            accepted=picks.map(i=>data.fixes[i]);
            stage='POST Review';decision=data.token+':'+picks.join(',');
            reply=await post(cmd,true);
        }
        if(review&&reply.startsWith('MSW_SAVE_ERROR:'))throw Error(reply);
        if(op==='help'&&!reply)reply=await post('get '+name+' uiSaveCheck help',false);
        if(!valid(reply))throw Error(reply||'empty response');
        if(review)updateReview();
        return reply;
    }catch(error){
        if(error.reviewStop)throw error;
        if(!error.message)error=Error(String(error));
        if(MSwitch_Diag_BlockText(error)){if(op==='branch'){MSwitch_Diag_ShowBlocked(error,'msw-branch-save-status');error.mswReason=MSwitch_Diag_BlockText(error)}throw error;}
        error.mswStage=stage+' · HTTP '+(http||'-')+' · '+replyKind;
        if(!/^(JS\/Perl version|HTTP 4|MSW_EDIT_CONFLICT|MSW_ID_|MSW_(?:BRANCH|DEVICE)_STRUCTURE|MSW_.*(?:INVALID|ERROR))/.test(error.message)){
            try{
                // Ein verlorener POST wird nur nachgelesen, niemals erneut gesendet.
                const receipt=editBase ? await post('get '+name+' uiSaveCheck '+id,false) : null;
                if(receipt!==null&&valid(receipt)){
                    reply=receipt;
                }else if(verify){
                    var u=new URL(location.pathname,location.href);u.searchParams.set('detail',name);
                    var abort=new AbortController(),timeout=setTimeout(()=>abort.abort(),20000);
                    try{
                    var res=await window.MSwitchTransport.request(u,{cache:'no-store',credentials:'same-origin',signal:abort.signal});
                    if(!res.ok||!verify(new DOMParser().parseFromString(await res.text(),'text/html')))throw Error('MISMATCH '+op);
                    }finally{clearTimeout(timeout)}
                    reply='';
                }else{
                    if(op==='trigger'){
                        // Nach bestätigter Autokorrektur kann der endgültige Timer vom Entwurf abweichen.
                        if(accepted.length)reply=receipt;
                        if(!valid(reply)){
                            reply=await post('get '+name+' uiSaveCheck triggerCompare '+cmd.split(' ')[3],false);
                            if(reply.startsWith('{')){
                                const result=JSON.parse(reply);
                                if(Array.isArray(result.diff)&&result.diff.length)throw Object.assign(Error('MSW_TRIGGER_MISMATCH'),{mswDiff:result.diff});
                            }
                        }
                    }else reply=receipt??await post('get '+name+' uiSaveCheck '+(op==='help'?'help':op==='logging'?'logging '+cmd.split(' ')[3]:id),false);
                    if(op==='help'&&!reply)reply=await post('get '+name+' uiSaveCheck help',false);
        if(!valid(reply))throw Error(reply||'empty response');
                }
                if(review)updateReview();
                MSwitch_SaveNotice(op,error,true);
                return reply;
            }catch(check){
                if(check.mswDiff)error.mswDiff=check.mswDiff;
                error.mswCheckCode='GET · '+((String(check.message).match(/MSW_[A-Z_]+|HTTP [0-9]{3}|AbortError|MISMATCH|HTML response/)||['?'])[0]);
            }
        }
        MSwitch_SaveNotice(op,error,false);throw error;
    }
}
function MSwitch_SaveBranch(name,command,snapshots){
    var url=new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+name+' '+command);url.searchParams.set('XHR','1');
    const ids=(snapshots||[]).map(s=>s[0].mswIdProof);
    if(ids.length && ids.every(Boolean))url.searchParams.set('mswBranchIds',JSON.stringify(ids.map(p=>p.entry)));
    return MSwitch_SaveRequest(url,'branch',null,snapshots).then(reply=>{
        for(const proof of ids){
            if(!proof?.row?.isConnected)continue;
            proof.row.setAttribute('idnumber',proof.id);
            if(proof.choice?.value===proof.id)delete proof.choice.mswChosenID;
        }
        return reply;
    });
}


function MSwitch_Trigger_Text(key, fallback) {
    var value = MSwitch_UI_Text(key);
    return value === '[' + key + ']' || !value ? fallback : value;
}
function MSwitch_Trigger_DependencySnapshot() {
    var root = document.getElementById('msw-modern-root');
    return JSON.stringify(Array.from(root.querySelectorAll(
        '#add_event,#trigon,#trigoff,#trigcmdon,#trigcmdoff,#Distributor select'
    )).map(function (field) { return [field.id, field.value]; }));
}
// Nur gespeicherte Dependency-Werte in die Baseline uebernehmen.
function MSwitch_Trigger_UpdateDependencyBaseline(kind) {
    if (!mswTriggerDependencyBaseline || !document.getElementById('msw-modern-root')) return;
    var old = JSON.parse(mswTriggerDependencyBaseline);
    var current = JSON.parse(MSwitch_Trigger_DependencySnapshot());
    function group(entry) {
        return entry[0] === 'add_event' ? 'trigger-1' :
            /^(trigon|trigoff|trigcmdon|trigcmdoff)$/.test(entry[0]) ? 'trigger-3' : 'distributor';
    }
    var changed = kind === 'devices' ? 'distributor' : kind;
    // Reihenfolge entspricht den Serverkarten (Events, Verteiler, Triggerdetails).
    mswTriggerDependencyBaseline = JSON.stringify(['trigger-1','distributor','trigger-3'].flatMap(function (key) {
        return (key === changed ? current : old).filter(function (entry) {return group(entry) === key;});
    }));
}
function MSwitch_Trigger_Bind() {
    var root = document.getElementById('msw-modern-root');
    if (!root) return;
    var sel = root.querySelector('#trigdevnew');
    if (sel) {
        mswTriggerSavedSource = DEVICETOTRIGGERSELECT;
        sel.onchange = function () {
            var whitelist = root.querySelector('#triggerwhitelist');
            if (whitelist) whitelist.style.visibility = this.value === 'all_events' ? 'visible' : 'collapse';
        };
    }
    MSwitch_Trigger_BindDetails(root);
    mswTriggerDependencyBaseline = MSwitch_Trigger_DependencySnapshot();
}
function MSwitch_Trigger_BindDetails(root) {
    ['trigon','trigoff','trigcmdoff','trigcmdon'].forEach(function (id) {
        var field = root.querySelector('#'+id);
        if (!field) return;
        var initial = field.value;
        field.onchange = function () {
            if (initial !== field.value) closetrigger(); else opentrigger();
        };
    });
}
async function MSwitch_Trigger_Save(transfer, selectedSource) {
    if (mswSectionBusy || mswSectionPending) { MSwitch_Section_Wait(); return; }
    var root = document.getElementById('msw-modern-root');
    var button = root && root.querySelector('#aw_trig');
    if(button&&!selectedSource){const err=Error('MSW_TRIGGER_INVALID');MSwitch_SaveNotice('trigger',err,false);MSwitch_UI_Feedback('msw-source-error',err.mswReason,'error',10000);return;}
    if (!button || mswTriggerBusy || mswTriggerPendingRefresh || mswEventSaveBusy) return;
    var trigger = button.closest('[data-msw-panel]');
    var changedSource = selectedSource !== mswTriggerSavedSource;
    var reviewedDependency=MSwitch_Trigger_DependencySnapshot(), reviewedSource=mswTriggerSavedSource;
    var dirty = reviewedDependency !== mswTriggerDependencyBaseline;
    if (changedSource && dirty && !(await MSwitch_Dialog.ask(MSwitch_Trigger_Text('trigger_discard_dependent',
        'Changing the trigger device replaces unsaved event and trigger settings. Continue?'),{titleKey:'dialog_change_trigger',actionKey:'dialog_continue',tone:'danger'}))) return;
    if (!root.isConnected || !button.isConnected || mswSectionBusy || mswSectionPending || mswTriggerBusy || mswTriggerPendingRefresh || mswEventSaveBusy || reviewedSource!==mswTriggerSavedSource || reviewedDependency!==MSwitch_Trigger_DependencySnapshot()) return;
    var replaceDependents = changedSource || !dirty;
    var status = root.querySelector('#msw-trigger-save-status');
    if (!status) {
        status = document.createElement('span');
        status.id = 'msw-trigger-save-status';
        status.setAttribute('role','status');
        status.style.cssText = 'display:inline-block;margin:5px 10px;overflow-wrap:anywhere;white-space:normal';
        button.after(status);
    }
    var dependentPanels = Array.from(root.querySelectorAll(
        '[data-msw-view-key="trigger-1"],[data-msw-view-key="trigger-3"],[data-msw-view-key="distributor"]'
    )).map(function (node) { return node.closest('[data-msw-panel]'); });
    function setBusy(busy, lockDependent) {
        mswTriggerBusy = busy;
        trigger.inert = busy;
        trigger.setAttribute('aria-busy',String(busy));
        button.disabled = busy || !!mswTriggerPendingRefresh;
        dependentPanels.forEach(function (panel) { panel.inert = lockDependent; });
    }
    function refresh() {
        setBusy(true,true);
        status.textContent = MSwitch_Trigger_Text('trigger_refreshing','Updating dependent sections…');
        var detailURL = new URL(location.pathname,location.href);
        detailURL.searchParams.set('detail',devicename);
        return MSwitch_SaveReadHtml(detailURL.href).then(function (html) {
            var fresh = new DOMParser().parseFromString(html,'text/html').querySelector('#msw-modern-root');
            if (!fresh || fresh.getAttribute('data-msw-device')!==devicename || typeof window.MSwitch_Modern_RefreshTriggerPanels !== 'function') throw new Error('MSwitch layout missing');
            var monitor = root.querySelector('#eventmonitor');
            var monitoring = monitor && monitor.checked;
            var wasPaused = !!(monitoring && mswEventMonitorPaused);
            // Die bisherige Liste nur bei unveraendertem Ausloesegeraet weiterfuehren.
            var previousEvents = monitoring && !changedSource && Array.isArray(events) ? events.slice() : [];
            window.MSwitch_Modern_RefreshTriggerPanels(fresh,replaceDependents);
            MSwitch_EditAdopt(fresh,replaceDependents?['detail','route','record','events']:['record']);
            DEVICETOTRIGGERSELECT = selectedSource;
            TRIGGERDEVICEHTML = selectedSource;
            mswTriggerSavedSource = selectedSource;
            if (replaceDependents) {
                DISTRIBUTLINES = Array.from(root.querySelectorAll('#Distributor select[id^="ideventNR"]')).reduce(function (max,element) {
                    var n = Number(element.id.slice('ideventNR'.length));
                    return Number.isInteger(n) ? Math.max(max,n+1) : max;
                },0);
                var newMonitor = root.querySelector('#eventmonitor');
                if (newMonitor) {
                    newMonitor.checked = !!monitoring;
                    MSwitch_EventMonitor_Set(newMonitor,previousEvents,wasPaused);
                } else { events = []; mswEventMonitorPaused = false; }
                MSwitch_Trigger_Bind();
            }
            MSwitch_EventSave_Sync(MSwitch_EventSave_State(fresh.ownerDocument || document));
            MSwitch_EditRefreshOK('trigger');
            mswTriggerPendingRefresh = null;
            setBusy(false,false);
            status.textContent = '✓ ' + MSwitch_Trigger_Text('trigger_saved','Device and time control saved');
            if (MSwitch_EventSave_State(document) === 'on') MSwitch_LiveEventSchedule();
        }).catch(function (error) { error.refreshScope='trigger';MSwitch_SaveNotice('refresh',error,false);
            // Der Set-Befehl war erfolgreich. Nicht nochmals speichern, sondern nur die Ansicht nachladen.
            mswTriggerPendingRefresh = refresh;
            setBusy(false,true);
            status.textContent = MSwitch_Trigger_Text('trigger_refresh_failed','Saved, but dependent sections could not be refreshed.');
            var retry = document.createElement('button');
            retry.type = 'button';retry.classList.add('msw-modern-control');
            retry.textContent = MSwitch_Trigger_Text('trigger_refresh_retry','Retry refresh');
            retry.addEventListener('click',function () { if (!mswTriggerBusy) refresh(); });
            status.appendChild(document.createTextNode(' '));
            status.appendChild(retry);
        });
    }
    MSwitch_LiveEventInvalidate();
    setBusy(true,true);
    status.textContent = MSwitch_Trigger_Text('trigger_saving','Saving…');
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+devicename+' set_trigger_ajax '+transfer);
    url.searchParams.set('XHR','1');
    MSwitch_SaveRequest(url,'trigger').then(function (response) {
        MSwitch_Diag_CheckBlocked(response);
        if (response.trim() !== 'MSW_TRIGGER_OK') throw new Error(response);
        if (window.MSwitch_Modern_DirtySaved) window.MSwitch_Modern_DirtySaved(['trigger-0']);
        mswTriggerPendingRefresh = refresh;
        return refresh();
    }).catch(function (error) {
        setBusy(false,false);
        if(error.reviewStop){status.textContent=error.message;return;}
        var blocked = MSwitch_Diag_BlockText(error);
        if (blocked) { status.textContent = blocked; MSwitch_Diag_ShowBlocked(error,'msw-trigger-blocked-status'); return; }
        status.textContent = error.mswReason || MSwitch_Trigger_Text('trigger_save_failed','Saving could not be confirmed. Check the current values before trying again.');
    });
}

$(document).on('click','#aw_trig',function () {
    if (mswEventAddBusy || mswEventAddPendingRefresh) { MSwitch_EventAdd_Wait(); return; }
    if (debug == 'on') {
        console.debug('#aw_trig')
    };
    var nm = $(t).attr("nm");
    trigdev = $("[name=trigdevnew]").val();

    timeon = $("[name=timeon]").val();
    if (typeof (timeon) == "undefined") {
        timeon = "NoTimer"
    };
    if (timeon == "") {
        timeon = "NoTimer"
    };

    timeoff = $("[name=timeoff]").val();
    if (typeof (timeoff) == "undefined") {
        timeoff = "NoTimer"
    };
    if (timeoff == "") {
        timeoff = "NoTimer"
    };

    timeononly = $("[name=timeononly]").val();
    if (typeof (timeononly) == "undefined") {
        timeononly = "NoTimer"
    };
    if (timeononly == "") {
        timeononly = "NoTimer"
    };

    timeoffonly = $("[name=timeoffonly]").val();
    if (typeof (timeoffonly) == "undefined") {
        timeoffonly = "NoTimer"
    };
    if (timeoffonly == "") {
        timeoffonly = "NoTimer"
    };

    timeonoffonly = $("[name=timeonoffonly]").val();
    if (typeof (timeonoffonly) == "undefined") {
        timeonoffonly = "NoTimer"
    };
    if (timeonoffonly == "") {
        timeonoffonly = "NoTimer"
    };

    trigdevcond = $("[name=triggercondition]").val();
    if (typeof (trigdevcond) == "undefined") {
        //alert ("cond undef");
        trigdevcond = "NoCondition";
    }
    if (trigdevcond == "") {
        //alert("cond leer");
        trigdevcond = "NoCondition";
    }

    //trigdevcond= str2hex(trigdevcond);

    //alert(trivdevcondHEX);

    //trigdevcond = trigdevcond.replace(/\\./g,'#[pt]');
    //trigdevcond = trigdevcond.replace(/:/g,'#[dp]');
    //trigdevcond= trigdevcond.replace(/~/g,'#[ti]');
    trigdevcond = trigdevcond.replace(/ /g, '#[sp]');

    trigwhite = $("[name=triggerwhitelist]").val();

    var transfer = trigdev + " " + timeon + " " + timeoff + " " + timeononly + " " + timeoffonly + " " + timeonoffonly + " " +
        trigdevcond + " " + trigwhite + " ";
    transfer = transfer.replace(/\n/g, '[NEXTTIMER]');
    transfer = transfer.replace(/\u2424/g, '[NEXTTIMER]');

    //alert(transfer);
    if (document.getElementById('msw-modern-root') && typeof window.MSwitch_Modern_RefreshTriggerPanels === 'function') {
        const bytes=new TextEncoder();
        const fields=[trigdev,timeon,timeoff,timeononly,timeoffonly,timeonoffonly,trigdevcond,trigwhite||''];
        const wire=fields.map(v=>Array.from(bytes.encode(String(v).replace(/\r\n?|\n|\u2424/g,'[NEXTTIMER]')),n=>n.toString(16).padStart(2,'0')).join(''));
        MSwitch_Trigger_Save('v2.'+wire.join('.'),trigdev);
    } else {
        var def = nm + " set_trigger  " + str2hex(transfer);
        location = location.pathname + "?detail=" + devicename + "&cmd=set " + window.MSwitchTransport.append(def);
    }
});

// -----------------------------------------------------------------------------
// Eingabefelder und Befehlszweig-Editor
// -----------------------------------------------------------------------------

// Passt die Anzahl sichtbarer Zeilen eines Textfelds an seinen Inhalt an.
function checklines(name) {
    if (checkfield != name) {
        text = $("[name=" + name + "]").val();
        var zeilen = 0;
        var pos = 0;
        while (pos !== -1) {
            zeilen++;
            pos = text.indexOf("\n", pos + 1);
        }
        checkfield = name;
        if (zeilen < 10) {
            zeilen = 10;
        }

        if (zeilen > 100) {
            zeilen = 100;
        }

        $("[name=" + name + "]").attr('rows', zeilen);
    }
    return;
}



// Blendet die Raw-Definition ein oder aus.
function raw() {
    if ($("#rawDef").length > 0) {
        $("#rawDef").remove();
        return;
    }

    window.MSwitchTransport.command(FW_root + '?cmd=set ' + devicename + ' getraw &XHR=1', function (data) {
        raw1(data)
    });
    return;
}

// Erzeugt das Textfeld mit der HEX-kodierten Raw-Definition.
function raw1(data) {
    var textAreaStyle = typeof AddCodeMirror == 'function' ? 'opacity:0' : '';
    $("#content").append('<div id="rawDef">' +
        '<textarea id="td_rawDef" rows="25" cols="60" style="width:99%; ' +
        textAreaStyle + '"/>' +
        '<br><br></div>');

    data = 'defmod ' + devicename + ' MSwitch HEX ' + data;
    document.getElementById('td_rawDef').value = data;

    $('html, body').animate({ scrollTop: $("#rawDef").offset().top }, 100);
    return;
}

// Öffnet den Editor des Befehlszweigs und merkt sich den Ausgangszustand.
function showedit(data) {
    field = data + "-EDIT";
    field1 = data + "-PLAIN";
    field2 = data + "-BUTTON";
    field3 = data + "-SAVE";

    fieldx = field.replace(/\./, '\\.');
    field1x = field1.replace(/\./, '\\.');
    field2x = field2.replace(/\./, '\\.');
    field3x = field3.replace(/\./, '\\.');

    if ($("#" + field3x).val() == "empty") {
        inhalt = generatesaved(data);
        $("#" + field3x).val(inhalt);
    }

    $("[name=" + fieldx + "]").css("display", "");
    $("[name=" + field1x + "]").css("display", "none");

    newname = $("#" + field2x).attr('text1');

    document.getElementById(field2).value = newname;

    check = "javascript: hideedit(\"" + data + "\") ";
    $("[name=" + field2x + "]").attr('onClick', check);

    field10 = data + "-SAVE-BUTTON";
    field10 = field10.replace(/\./, '\\.');

    $("#" + field10).css("display", "none");
    return;
}

// Schließt den Editor, aktualisiert die Kurzansicht und prüft auf Änderungen.
function hideedit(data) {
    datax = data.replace(/\./, '\\.');

    fieldx = datax + "-EDIT";
    field1x = datax + "-PLAIN";
    field2x = datax + "-BUTTON";
    field3x = datax + "_plain1";
    field6x = datax + "_plain2";

    $("[name=" + fieldx + "]").css("display", "none");
    $("[name=" + field1x + "]").css("display", "block");

    newname = $("#" + field2x).attr('text2');
    document.getElementById(field2).value = newname;

    check = "javascript: showedit(\"" + data + "\") ";
    $("[name=" + field2x + "]").attr('onClick', check);

    field4x = datax + "_on";
    inhalt1 = "CMD1: " + $('#' + field4x + '').val();

    field5x = "cmdonopt" + datax + "1";
    inhalt2 = $('#' + field5x + '').val();

    newinhalt = inhalt1 + " " + inhalt2;

    field4x = datax + "_off";
    inhalt1 = "CMD2: " + $('#' + field4x + '').val();
    field5x = "cmdoffopt" + datax + "1";
    inhalt2 = $('#' + field5x + '').val();
    newinhalt1 = inhalt1 + " " + inhalt2;
    devicetypetest = $("[name=devicename" + datax + "]").val();
    let result = devicetypetest.match(/FreeCmd-AbsCmd.*/ig);

    if (result == null) {
        $("#" + field3x + "").text(newinhalt);
        $("#" + field6x + "").text(newinhalt1);
    } else {
        cmdonopt = $("[name=cmdonopt" + datax + "]").val();
        cmdoffopt = $("[name=cmdoffopt" + datax + "]").val();
        textbreak = $("#" + field3x + "").attr('cut');

        if (cmdonopt.length > textbreak) {
            $("#" + field3x + "").text("" + $("#" + field3x + "").attr('text'));
        } else {
            $("#" + field3x + "").text("CMD1: cmd " + cmdonopt);
        }

        if (cmdoffopt.length > textbreak) {
            $("#" + field6x + "").text("" + $("#" + field3x + "").attr('text'));
        } else {
            $("#" + field6x + "").text("CMD2: cmd " + cmdoffopt);
        }
    }

    var inhalt = generatesaved(data);
    var testfeld = datax + "-SAVE";
    var testinhalt = $("#" + testfeld).val();

    if (testinhalt != inhalt) {
        field10 = datax + "-SAVE-BUTTON";
        $("#" + field10).css("display", "block");
    }
    return;
}

// -----------------------------------------------------------------------------
// Konfigurationsgerät und Undo
// -----------------------------------------------------------------------------

// Config-Service ueber vorhandene lokale Installationsroutine anlegen.
// Nur nach ausdruecklicher Serverbestaetigung den Kopfzeilen-Button umschalten.
function instconf(button) {
    button = button || document.getElementById('msw-header-config-service');
    if (!button || button.disabled) return;
    if (button.dataset.mswConfigDevice) { openconf(button); return; }
    var caption = button.querySelector('small');
    if (!caption) return;
    var oldText = caption.textContent;
    var oldTitle = button.title;
    var pending = MSwitch_Trigger_Text('js_config_installing','Installing Config-Service…');
    button.disabled = true;
    button.setAttribute('aria-busy','true');
    caption.textContent = pending;
    button.title = pending;
    MSwitch_UI_Feedback('msw-config-status',pending,'pending',0);
    var url = new URL(location.pathname,location.href);
    url.searchParams.set('cmd','set '+devicename+' createconf ajax');
    url.searchParams.set('XHR','1');
    return MSwitch_SaveRequest(url,'config').then(function (response) {
        MSwitch_Diag_CheckBlocked(response);
        var match = response.trim().match(/^MSW_CONFIG_OK:([^\s<>]+)$/);
        if (!match) throw new Error('Installation not confirmed');
        CONFIGD = match[1];
        button.dataset.mswConfigDevice = CONFIGD;
        button.classList.add('is-installed');
        caption.textContent = MSwitch_Trigger_Text('js_openconf','Installed – open device');
        button.title = caption.textContent;
        MSwitch_UI_Feedback('msw-config-status',MSwitch_Trigger_Text('js_config_installed','Config-Service installed successfully.'),'success',6500);
    }).catch(function (error) {
        caption.textContent = oldText;
        button.title = oldTitle;
        if (MSwitch_Diag_ShowBlocked(error,'msw-config-status')) return;
        if(error.mswReason)MSwitch_UI_Feedback('msw-config-status',error.mswReason,'error',12000);
        else MSwitch_UI_Feedback('msw-config-status',MSwitch_Trigger_Text('js_config_failed','Installation could not be confirmed. Check FHEM log before retrying.'),'error',12000);
    }).finally(function () {
        button.disabled = false;
        button.removeAttribute('aria-busy');
    });
}

// Oeffnet das vorhandene Konfigurationsgeraet in einem neuen Tab.
function openconf(button) {
    var nm = (button && button.dataset.mswConfigDevice) || CONFIGD;
    if (!nm) return;
    var co = new URL(location.pathname,location.href);
    co.searchParams.set('detail',nm);
    window.open(co.href);
}

// -----------------------------------------------------------------------------
// Befehlsdetails und Vergleich des Bearbeitungsstands
// -----------------------------------------------------------------------------

// >>> MSW_MODERN_BRANCH_INFO BEGIN: nativer FHEM-Dialog, nur lesende Ansicht.
function MSwitch_Modern_BranchInfo(root, values) {
    function label(key) {
        return MSwitch_UI_Text(key).replace(/:\s*$/, '');
    }
    function element(tag, cls, value) {
        var el = document.createElement(tag);
        if (cls) el.className = cls;
        if (value !== undefined) el.textContent = value == null || value === '' ? '—' : String(value);
        return el;
    }
    function field(name, value, code) {
        var item = element('div', 'msw-branch-info-field');
        item.appendChild(element('div', 'msw-branch-info-label', name));
        item.appendChild(element(code ? 'pre' : 'div', code ? 'msw-branch-info-code' : 'msw-branch-info-value',
            value == null || value === '' ? '—' : value));
        return item;
    }
    function card(n, cmd, condition, delay, time) {
        var section = element('section', 'msw-branch-info-card');
        section.appendChild(element('h3', 'msw-branch-info-card-title', 'CMD' + n));
        var fields = element('div', 'msw-branch-info-fields');
        // Die zusammenfassende CMD-Kennung steht bereits in der Karten-Ueberschrift.
        // Nur diese Kennung entfernen; Befehle und Bedingungen unveraendert anzeigen.
        var command = String(cmd == null ? '' : cmd).replace(new RegExp('^CMD' + n + ':\\s*', 'i'), '');
        fields.appendChild(field(label('command_label'), command, true));
        fields.appendChild(field(label('js_condition' + n), condition, true));
        fields.appendChild(field(label('js_delay' + n),
            [delay, time].filter(function (v) { return v != null && v !== ''; }).join(' '), false));
        section.appendChild(fields);
        return section;
    }
    var title = label('branches') + ' · ' + label('info');
    var panel = element('div', 'msw-branch-info');
    panel.id = 'msw-branch-info';
    panel.appendChild(card(1, values.cmd1, values.condon, values.onatdelay1, values.onatdelay2));
    panel.appendChild(card(2, values.cmd2, values.condoff, values.offatdelay1, values.offatdelay2));
    var repeat = element('div', 'msw-branch-info-repeat');
    repeat.appendChild(field(label('js_repeats'), values.repeatcount, false));
    if (values.repeattime != null && values.repeattime !== '') {
        repeat.appendChild(field(label('js_repeatdelay'), values.repeattime, false));
    }
    panel.appendChild(repeat);

    if (!document.getElementById('msw-branch-info-style')) {
        var style = document.createElement('style');
        style.id = 'msw-branch-info-style';
        style.textContent = `
.ui-dialog.msw-branch-info-dialog:has(#msw-branch-info) {
    box-sizing:border-box; max-width:calc(100vw - 24px);
    padding:0!important; border:1px solid var(--msw-border)!important;
    border-radius:12px!important; background:var(--msw-card)!important;
    color:var(--msw-ink)!important; box-shadow:0 12px 36px rgba(0,0,0,.24);
    font:14px/1.45 system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
}
.msw-branch-info-dialog .ui-dialog-titlebar {
    box-sizing:border-box; display:block!important; min-height:44px;
    padding:10px 14px!important; background:var(--msw-soft)!important;
    background-image:none!important; color:var(--msw-accent)!important;
    border:0!important; border-bottom:1px solid var(--msw-border)!important;
    border-radius:11px 11px 0 0!important;
}
.msw-branch-info-dialog .ui-dialog-titlebar .ui-dialog-title {
    display:block!important; color:var(--msw-accent)!important; font-weight:650;
    font-size:16px; white-space:normal; overflow-wrap:anywhere;
}
.msw-branch-info-dialog .ui-dialog-content {
    box-sizing:border-box; padding:12px!important; min-width:0!important;
    max-height:calc(100vh - 128px); max-height:calc(100dvh - 128px);
    overflow:auto!important; background:var(--msw-card)!important;
    color:var(--msw-ink)!important;
}
#msw-branch-info, #msw-branch-info * {box-sizing:border-box}
#msw-branch-info {
    width:100%; min-width:0; display:grid;
    grid-template-columns:repeat(2,minmax(0,1fr)); gap:10px;
    text-align:left; white-space:normal; color:var(--msw-ink);
}
#msw-branch-info .msw-branch-info-card {
    min-width:0; overflow:hidden; background:var(--msw-card);
    border:1px solid var(--msw-border); border-radius:8px;
}
#msw-branch-info .msw-branch-info-card-title {
    margin:0; padding:9px 11px; background:var(--msw-soft);
    color:var(--msw-accent); font:650 15px/1.4 system-ui,sans-serif;
    border-bottom:1px solid var(--msw-border);
}
#msw-branch-info .msw-branch-info-fields {display:grid; gap:11px; padding:11px; min-width:0}
#msw-branch-info .msw-branch-info-field {min-width:0}
#msw-branch-info .msw-branch-info-label {
    margin:0 0 4px; color:var(--msw-muted); font-weight:600; font-size:12px;
}
#msw-branch-info .msw-branch-info-code {
    margin:0; padding:8px; max-width:100%; min-width:0;
    background:var(--msw-bg); color:var(--msw-ink);
    border:1px solid var(--msw-border); border-radius:6px;
    font:13px/1.5 ui-monospace,SFMono-Regular,Consolas,monospace;
    white-space:pre-wrap; overflow-wrap:anywhere; word-break:normal;
    overflow:visible; max-height:none;
}
#msw-branch-info .msw-branch-info-value {
    color:var(--msw-ink); font-size:13px; white-space:pre-wrap; overflow-wrap:anywhere;
}
#msw-branch-info .msw-branch-info-repeat {
    grid-column:1/-1; display:grid; grid-template-columns:repeat(auto-fit,minmax(min(150px,100%),1fr));
    gap:10px; padding:10px 12px; background:var(--msw-bg);
    border:1px solid var(--msw-border); border-radius:6px;
}
#msw-branch-info .msw-branch-info-repeat .msw-branch-info-value {font-weight:600; font-size:15px}
.msw-branch-info-dialog .ui-dialog-buttonpane {
    margin:0!important; padding:10px 12px!important; border:0!important;
    border-top:1px solid var(--msw-border)!important;
    border-radius:0 0 11px 11px; background:var(--msw-card)!important;
}
.msw-branch-info-dialog .ui-dialog-buttonpane button {
    min-width:88px; min-height:36px; margin:0!important; padding:8px 18px!important;
    border:1px solid var(--msw-accent)!important; border-radius:6px!important;
    background:var(--msw-accent)!important; background-image:none!important;
    color:var(--msw-bg)!important; font:inherit!important; font-weight:600!important;
}
.msw-branch-info-dialog .ui-dialog-buttonpane button:focus-visible {
    outline:2px solid var(--msw-accent); outline-offset:2px;
}
.ui-widget-overlay.msw-branch-info-overlay {
    background:rgba(0,0,0,.32)!important; background-image:none!important; opacity:1!important;
}
@media (max-width:720px) {
    #msw-branch-info {grid-template-columns:minmax(0,1fr)}
    .msw-branch-info-dialog .ui-dialog-content {padding:10px!important}
    .msw-branch-info-dialog .ui-dialog-buttonpane .ui-dialog-buttonset {float:none!important; width:100%}
    .msw-branch-info-dialog .ui-dialog-buttonpane button {width:100%; min-height:44px}
}
`;
        document.head.appendChild(style);
    }
    var previousOverlays = Array.from(document.querySelectorAll('.ui-widget-overlay'));
    // Textwerte wurden ausschliesslich per textContent eingesetzt; keine Befehlsausfuehrung.
    FW_okDialog(panel.outerHTML);

    function decorate() {
        var info = document.getElementById('msw-branch-info');
        var dialog = info && info.closest('.ui-dialog');
        var content = info && info.closest('.ui-dialog-content');
        if (!dialog || !content) return false;
        if (typeof dialog.mswBranchInfoCleanup === 'function') dialog.mswBranchInfoCleanup();
        dialog.classList.add('msw-branch-info-dialog');
        var keys = ['--msw-bg','--msw-card','--msw-ink','--msw-muted','--msw-border','--msw-accent','--msw-soft'];
        function theme() {
            var palette = window.getComputedStyle(root);
            keys.forEach(function (key) {
                var value = palette.getPropertyValue(key).trim();
                if (value) dialog.style.setProperty(key, value);
            });
        }
        theme();
        var overlays = Array.from(document.querySelectorAll('.ui-widget-overlay')).filter(function (overlay) {
            return previousOverlays.indexOf(overlay) === -1;
        });
        var overlay = overlays.length === 1 ? overlays[0] : null;
        if (overlay) overlay.classList.add('msw-branch-info-overlay');
        var widget = $(content);
        var observer = typeof MutationObserver !== 'undefined' ? new MutationObserver(theme) : null;
        if (observer) observer.observe(root, {attributes:true, attributeFilter:['style']});
        function fit() {
            if (!dialog.isConnected || !dialog.contains(info)) { cleanup(); return; }
            try {
                widget.dialog('option', {
                    title:title,
                    width:Math.max(1, Math.min(860, window.innerWidth - 24)),
                    height:'auto',
                    maxHeight:Math.max(120, window.innerHeight - 24),
                    position:{my:'center', at:'center', of:window, collision:'fit'}
                });
            } catch (e) {
                // Bei aelteren FHEMWEB-Versionen bleiben der native Dialog und CSS nutzbar.
            }
        }
        function cleanup() {
            window.removeEventListener('resize', fit);
            if (observer) observer.disconnect();
            if (overlay) overlay.classList.remove('msw-branch-info-overlay');
            dialog.classList.remove('msw-branch-info-dialog');
            keys.forEach(function (key) { dialog.style.removeProperty(key); });
            widget.off('dialogclose.mswBranchInfo', cleanup);
            delete dialog.mswBranchInfoCleanup;
        }
        dialog.mswBranchInfoCleanup = cleanup;
        widget.one('dialogclose.mswBranchInfo', cleanup);
        window.addEventListener('resize', fit);
        fit();
        return true;
    }
    if (!decorate()) window.setTimeout(decorate, 0);
}
// <<< MSW_MODERN_BRANCH_INFO END

// Zeigt die Details des ausgewählten Befehlszweigs an.
function Fullinf(data) {
    data = data.replace(/\./, '\\.');

    condon = $("#conditionon" + data + "").val();
    condoff = $("#conditionoff" + data + "").val();
    cmd1 = $("#" + data + "_plain1").text();
    cmd2 = $("#" + data + "_plain2").text();
    onatdelay1 = $("[name=onatdelay" + data + "] option:selected").text();
    onatdelay2 = $("#timeseton" + data).val();
    offatdelay1 = $("[name=offatdelay" + data + "] option:selected").text();
    offatdelay2 = $("#timesetoff" + data).val();
    repeatcount = $("[name=repeatcount" + data + "]").val();
    repeattime = $("[name=repeattime" + data + "]").val();

    devicetypetest = $("[name=devicename" + data + "]").val();
    let result = devicetypetest.match(/FreeCmd-AbsCmd.*/ig);

    if (result == null) {
        condon = $("#conditionon" + data + "").val();
        condoff = $("#conditionoff" + data + "").val();
    } else {
        condon = $("[name=cmdonopt" + data + "]").val();
        condoff = $("[name=cmdoffopt" + data + "]").val();
    }

    var modernRoot = document.getElementById('msw-modern-root');
    if (modernRoot) {
        MSwitch_Modern_BranchInfo(modernRoot, {
            cmd1:cmd1, cmd2:cmd2, condon:condon, condoff:condoff,
            onatdelay1:onatdelay1, onatdelay2:onatdelay2,
            offatdelay1:offatdelay1, offatdelay2:offatdelay2,
            repeatcount:repeatcount, repeattime:repeattime
        });
        return;
    }

    text = "<table width='100%' border='0'>";
    text = "<tr>";
    text += "<td>Cmd1:&nbsp;</td>";
    text += "<td>" + cmd1 + "</td>";
    text += "</tr>"
    text += "<td>Cmd2:&nbsp;</td>";
    text += "<td>" + cmd2 + "</td>";
    text += "</tr>"
    text += "<td>" + MSwitch_UI_Text("js_condition1") + "&nbsp;</td>";
    text += "<td>" + condon + "</td>";
    text += "</tr>";
    text += "<td>" + MSwitch_UI_Text("js_condition2") + "&nbsp;</td>";
    text += "<td>" + condoff + "</td>";
    text += "</tr>";
    text += "<td>" + MSwitch_UI_Text("js_delay1") + "&nbsp;</td>";
    text += "<td>" + onatdelay1 + " " + onatdelay2 + "</td>";
    text += "</tr>";
    text += "<td>" + MSwitch_UI_Text("js_delay2") + "&nbsp;</td>";
    text += "<td>" + offatdelay1 + " " + offatdelay2 + "</td>";
    text += "</tr>";
    text += "<td>" + MSwitch_UI_Text("js_repeats") + "&nbsp;</td>";
    text += "<td>" + repeatcount + "</td>";
    text += "</tr>";
    text += "<td>" + MSwitch_UI_Text("js_repeatdelay") + "&nbsp;</td>";
    text += "<td>" + repeattime + "</td>";
    text += "</tr>";
    text += "</table>";
    FW_okDialog(text);
    return;
}

// Erzeugt eine Vergleichszeichenfolge aus den Werten des Befehlszweigs.
function generatesaved(data) {
    datax = data.replace(/\./, '\\.');

    devicetypetest = $("[name=devicename" + datax + "]").val();
    let result = devicetypetest.match(/FreeCmd-AbsCmd.*/ig);

    //return;
    if (result == null) {
        condon = $("#conditionon" + datax + "").val();
        condoff = $("#conditionoff" + datax + "").val();

        cmd1 = $("#" + datax + "_plain1").text();
        cmd2 = $("#" + datax + "_plain2").text();

        showreihe = $("[name=showreihe" + datax + "] option:selected").text();
        idreihe = $("[name=idreihe" + datax + "] option:selected").text();
        prioreihe = $("[name=reihe" + datax + "] option:selected").text();
        onatdelay1 = $("[name=onatdelay" + datax + "] option:selected").text();
        onatdelay2 = $("#timeseton" + datax).val();
        offatdelay1 = $("[name=offatdelay" + datax + "] option:selected").text();
        offatdelay2 = $("#timesetoff" + data).val();

        repeatcount = $("[name=repeatcount" + datax + "]").val();
        repeattime = $("[name=repeattime" + datax + "]").val();
        //cmdonopt=$("[name=cmdonopt"+data+"]").text();
        data1 = "ID:" + idreihe + "_Anzeige:" + showreihe + "_Prio" + prioreihe + "_" + condon + condoff + cmd1 + cmd2 +
            onatdelay1 + offatdelay1 + onatdelay2 + offatdelay2 + repeatcount + repeattime;
    } else {
        cmdonopt = $("[name=cmdonopt" + datax + "]").val();
        cmdoffopt = $("[name=cmdoffopt" + datax + "]").val();
        showreihe = $("[name=showreihe" + datax + "] option:selected").text();
        idreihe = $("[name=idreihe" + datax + "] option:selected").text();
        prioreihe = $("[name=reihe" + datax + "] option:selected").text();
        onatdelay1 = $("[name=onatdelay" + datax + "] option:selected").text();
        onatdelay2 = $("#timeseton" + data).val();
        offatdelay1 = $("[name=offatdelay" + datax + "] option:selected").text();
        offatdelay2 = $("#timesetoff" + data).val();
        repeatcount = $("[name=repeatcount" + datax + "]").val();
        repeattime = $("[name=repeattime" + datax + "]").val();
        data1 = "ID:" + idreihe + "_Anzeige:" + showreihe + "_Prio" + prioreihe + "_" + cmdonopt + cmdoffopt + onatdelay1 +
            offatdelay1 + onatdelay2 + offatdelay2 + repeatcount + repeattime;
    }
    data1 = data1.replace(LANGUAGE !== "DE" && LANGUAGE !== "EN" ? /[^0-9a-zA-Z\u00C0-\uFFFF]/g : /[^0-9a-zA-Z]/g, "");
    return data1;
}

async function testfeld(data) {
    await MSwitch_Dialog.notice($("[name=cmdonopt" + data + "]").val());
    $("[name=cmdonopt" + data + "]").val("changed");

    return;
}

// Öffnet sämtliche Befehlszweig-Editoren.
function editall() {
    $.each($("[name$='-BUTTON']"), function (key) {
        var feld = this.id;
        feld = feld.replace(/-BUTTON/g, "");
        showedit(feld);
        return;
    });
    return;
}

// Schließt die geöffneten Befehlszweig-Editoren.
function closeall() {
    $.each($("[name$='-BUTTON']"), function (key) {
        var feld = this.id;
        feldx = feld.replace(/\./, '\\.');
        //alert(feld);
        var tfeld = feldx.replace(/-BUTTON/g, "");
        var field1 = tfeld + "-PLAIN";
        var css = $("[name=" + field1 + "]").css('display');

        if (css == 'none') {
            tfeld = tfeld.replace(/\\\./, '.');
            hideedit(tfeld);
        }
        return;
    });
    return;
}

// Verarbeitet die Auswahl im zusätzlichen Befehlsmenü.
function execbottomline(data) {
    if (data == 'rawDef') {
        raw();
        $('#moreCmds option').removeAttr('selected');
    }
    if (data == 'reset') {
        reset('check')
        $('#moreCmds option').removeAttr('selected');
    }
}

// -----------------------------------------------------------------------------
// Zeichenketten und HEX-Kodierung
// -----------------------------------------------------------------------------

// Konvertiert Zeichen in die bisherige MSwitch-HEX-Darstellung.
function str2hex(arg) {
    var result = "";
    for (i = 0; i < arg.length; i++) {
        hex = arg.charCodeAt(i).toString(16);
        result += ("0" + hex).slice(-2) + " ";
    }

    /*
    2021.10.23 17:32:50 0:ä Ã¤ -> c3 a4
    2021.10.23 17:32:50 0:ö Ã¤ -> c3 b6
    2021.10.23 17:32:50 0:ü Ã¤ -> c3 bc
    2021.10.24 06:03:46 0:Ä Ã„ -> c3 84   c4
    2021.10.24 06:03:46 0:Ö Ã– -> c3 96   d6
    2021.10.24 06:03:46 0:Ü Ãœ -> c3 9c   dc
    2021.10.24 06:03:46 0:ß ÃŸ -> c3 9f    df*/

    result = result.replace(/e4/g, 'c3 a4');
    result = result.replace(/f6/g, 'c3 b6');
    result = result.replace(/fc/g, 'c3 bc');
    result = result.replace(/c4/g, 'c3 84');
    result = result.replace(/d6/g, 'c3 96');
    result = result.replace(/dc/g, 'c3 9c');
    result = result.replace(/df/g, 'c3 9f');

    result = result.replace(/ /g, '');

    return result;
}

// Erzeugt aus den HEX-Zeichenpaaren eine Zeichenkette.
function hext2str(arg) {
    var j;
    var hexes = arg.match(/.{1,2}/g) || [];
    var result = "";
    for (j = 0; j < hexes.length; j++) {
        result += String.fromCharCode(parseInt(hexes[j], 16));
    }
    return result;
}


/* MSW_MODERN_STABLE_WIDTH: only the modern detail view. */
(function () {
    var style = document.createElement('style');
    style.id = 'msw-modern-stable-width';
    style.textContent = [
        'html:has(#msw-modern-root) {scrollbar-gutter:stable}',
        '#msw-modern-root {display:block;width:100%!important;max-width:100%!important;min-width:0!important;box-sizing:border-box}',
        '#content :is(table,div):has(#msw-modern-root) {min-width:0;box-sizing:border-box}',
        '#content table:has(#msw-modern-root) {width:100%!important;max-width:100%!important;table-layout:fixed}',
        '#content div:has(#msw-modern-root) {width:100%;max-width:100%}',
        '#msw-modern-root :is(select,input,textarea) {min-width:0;max-width:100%}',
        '#msw-modern-root :is(.msw-modern-card,.msw-modern-actions) {min-width:0;max-width:100%}'
    ].join('\n');
    if (!document.getElementById(style.id)) document.head.appendChild(style);
})();


;(()=>{
 const panel=document.querySelector('#msw-all-debug [data-rule-admin]');
 if(!panel&&!document.querySelector('[data-msw-learn]'))return;
 if(document.getElementById('msw-learning-style'))return;
 const t=window.MSwitch_UI_Texts||{};
 const style=document.createElement('style');style.id='msw-learning-style';
 style.textContent=[
 '#msw-all-debug [data-rule-admin]','#msw-all-debug [data-learning-stats]',
 '#msw-all-debug .msw-load>div:has([data-load="mode"])',
 '#msw-all-debug .msw-load>div:has([data-load="Learning"])',
 '#msw-all-debug .msw-load>div:has([data-load="Rules"])',
 'dt:has(+dd[data-msw-learn])','dd[data-msw-learn]'
 ].map(x=>'html:not(.msw-learning-enabled) '+x).join(',')+'{display:none!important}';
 document.head.append(style);
 let pending=false,box,notice;
 const channel=typeof BroadcastChannel==='function'?new BroadcastChannel('msw-learning-'+location.pathname):null;
 async function ask(cmd){
   const u=new URL(location.pathname,location.href);
   u.searchParams.set('XHR','1');u.searchParams.set('cmd',cmd);
   const res=await window.MSwitchTransport.request(u,{cache:'no-store',credentials:'same-origin'});
   if(!res.ok)throw Error();
   return res.json();
 }
 function display(on){
   document.documentElement.classList.toggle('msw-learning-enabled',on);
   if(panel&&!on){
     panel.open=false;
     const stats=document.querySelector('#msw-all-debug [data-learning-stats]');
     if(stats)stats.open=false;
   }
   if(box){box.checked=on;box.disabled=false;notice.textContent=on?t.learn_on_msg:t.learn_off_msg}
 }
 async function refresh(){
   if(pending)return;
   pending=true;
   try{
     const data=await ask('jsonlist2 MSwitch_Config MSwitch_Learning');
     const row=data.Results?.find(x=>x.Name==='MSwitch_Config');
     if(!row)throw Error();
     display(row.Readings?.MSwitch_Learning?.Value==='on');
   }catch(e){if(notice)notice.textContent=t.learn_unavailable}
   finally{pending=false}
 }
 if(channel)channel.onmessage=()=>refresh();
 window.addEventListener('pageshow',e=>{if(e.persisted)refresh()});
 if(panel){
   const debug=panel.closest('#msw-all-debug');
   const row=document.createElement('div');
   row.style.cssText='padding:12px;margin:10px 0;border:1px solid var(--msw-border,#aaa);border-radius:8px;display:flex;align-items:center;gap:12px;flex-wrap:wrap';
   const label=document.createElement('label');
   label.style.cssText='display:flex;align-items:center;gap:10px;font-weight:bold;cursor:pointer';
   box=document.createElement('input');box.type='checkbox';box.disabled=true;
   box.style.cssText='width:21px;height:21px;accent-color:var(--msw-accent,#22673b)';
   label.append(box,' '+t.learn_title);
   const help=document.createElement('button');help.type='button';help.textContent='ⓘ';help.title=t.learn_guide;
   help.setAttribute('aria-label',help.title);help.style.cssText='min-height:32px;min-width:32px;cursor:pointer;font-size:21px';
   notice=document.createElement('span');notice.setAttribute('role','status');notice.style.cssText='flex:1 1 270px;line-height:1.45';
   row.append(label,help,notice);
   row.id='msw-learning-switch';
   debug.insertBefore(row,debug.querySelector('[data-safe-current]') || panel);
   box.onchange=async()=>{
      const on=box.checked;
      if(pending){box.checked=!on;return}
      pending=true;box.disabled=true;
      try{
        const mode=on?'on':'off';
        const r=await window.MSwitch_AjaxWrite('set MSwitch_Config diag8Learning switch '+mode,'learning');
        if(+r.ok!==1||r.mode!==mode)throw Error();
        display(on);channel?.postMessage('refresh');
      }catch(e){pending=false;await refresh();notice.textContent=t.learn_unavailable+' '+e.message}
      finally{pending=false}
   };
   const format=host=>{
     const doc=host.shadowRoot?.querySelector('#MSwitch_Config');
     if(!doc||doc.dataset.learnGuide)return;
     doc.dataset.learnGuide='1';
     for(const p of doc.querySelectorAll('p')){
       if(!p.textContent.includes(' ¶ '))continue;
       const block=document.createElement('section');block.id='msw-learning-guide';
       for(const entry of p.textContent.split(' ¶ ')){
         const bits=entry.split(' » ');
         const line=document.createElement('p');
         if(bits.length>1){
            const strong=document.createElement('strong');strong.textContent=bits.shift();
            line.append(strong,document.createElement('br'));
         }
         line.append(bits.join(' » '));line.style.lineHeight='1.55';block.append(line);
       }
       p.replaceWith(block);
     }
   };
   new MutationObserver(records=>{for(const r of records)for(const host of r.addedNodes)if(host.shadowRoot)format(host)})
    .observe(document.body,{childList:true});
   help.onclick=()=>{
     window.MSwitch_Config_OpenCommandref();
     const host=document.body.lastElementChild;format(host);
     host.shadowRoot?.getElementById('msw-learning-guide')?.scrollIntoView({block:'start'});
   };
   const open=()=>{
     if(!panel.open||panel.learningReady||!document.documentElement.classList.contains('msw-learning-enabled'))return;
     import(FW_root+'/pgm2/MSwitch_Diagnose.js?v=20261230f').then(m=>m.attach(panel)).catch(e=>{panel.querySelector('summary').title=String(e)});
   };
   panel.addEventListener('toggle',open);
 }
 refresh();
})();


// Gemeinsame Vorschau für Einzel- und Gesamtdiagnose. Kein Schreiben im Dialog.
window.MSwitch_CompactFix=async function(device,menu,load,batch){
 const lang=window.MSwitch_UI_Texts||{},t=lang.diag_steps.split('~'),g=lang.diag_group.split('~');
 const title=x=>(x.number?x.number+' · ':'')+(x.code==='CONFIG_IMPORT_TEMPORAER'?lang.diag_import_title:t[({condition:16,delay:17,timer:18,storage:19,group:12,target:12})[x.field]||
 ({DISTRIBUTOR_DOPPELT:22,SNIPPET_DOPPELT:23,ZWEIG_DOPPELT:24,GRUPPE_UNGENUTZT:25,COMMAND_UNKNOWN:26,ARGUMENT_UNKNOWN:27,TIMER_FELD_DOPPELT:18})[x.code]||(x.code?.includes('_ID_')?21:28)]);
 const groups=new Map();
 for(const x of menu){
   const key=JSON.stringify([x.field,x.branch,x.member,x.cmd,x.code,x.id,x.before]);
   if(!groups.has(key))groups.set(key,[]);
   groups.get(key).push(x);
 }
 const entries=[...groups.values()],same=menu.every(x=>x.field==='group'&&x.branch===menu[0].branch);
 const dlg=document.createElement('dialog');
 dlg.setAttribute('aria-label',t[0]+' · '+device);
 dlg.style.cssText='width:min(94vw,570px);max-height:88vh;overflow:auto;box-sizing:border-box;padding:20px;border:1px solid #bbc6af;border-radius:10px;background:#fffff3;color:#20382c;font:15px/1.5 Arial,sans-serif;overflow-wrap:anywhere;box-shadow:0 12px 32px #28352133';
 function el(tag,text,parent=dlg,css=''){
  const node=document.createElement(tag);node.style.cssText=css;node.textContent=text??'';parent.append(node);return node;
 }
 function btn(parent,text,fn,primary=false){
  const b=el('button',text,parent,'cursor:pointer;font:inherit;width:auto;height:auto;white-space:normal;padding:8px 14px;border:1px solid #739675;border-radius:5px;background:'+(primary?'#20673d;color:white':'#fffff6;color:#185735'));
  b.type='button';b.onclick=fn;return b;
 }
 let picked=entries[0],current=picked[0],data,action,item,done,fail;
 const result=new Promise((yes,no)=>{done=yes;fail=no});
 function exit(value){dlg.close();done(value)}
 dlg.onclose=()=>{dlg.remove();done(null)};
 function page(step,topic){
  dlg.replaceChildren();dlg.scrollTop=0;
  el('strong',t[0]+' · '+device,dlg,'color:#216540');
  el('span',step+' / 3',dlg,'float:right;color:#516353');
  el('div',topic,dlg,'font-size:20px;font-weight:bold;border-bottom:1px solid #d9decd;padding-bottom:10px;margin-bottom:12px');
 }
 function nav(back,next,fn){
  const bar=el('div','',dlg,'display:flex;justify-content:space-between;gap:8px;flex-wrap:wrap;margin-top:18px');
  btn(bar,back?t[4]:t[3],back||(()=>exit(null)));
  return btn(bar,next,fn,true);
 }
 function radio(parent,text,active,fn,disabled=false){
  const row=el('label','',parent,'display:flex;align-items:center;gap:10px;padding:11px;border-bottom:1px solid #dfe3d3;cursor:pointer;white-space:normal');
  const r=el('input','',row,'accent-color:#20673d;width:17px;height:17px;flex:none');
  r.type='radio';r.name='msw-compact-action';r.checked=active;r.disabled=disabled;
  if(disabled)row.style.opacity='.55';
  row.append(document.createTextNode(text));
  function paint(){for(const x of parent.children)x.style.background=x.querySelector('input')?.checked?'#e5f2e3':''}
  r.onchange=()=>{paint();fn()};if(active)row.style.background='#e5f2e3';return row;
 }
 function details(label,value){
  const d=el('details','',dlg,'margin-top:12px;color:#415444');el('summary',label,d,'cursor:pointer');el('div',value,d,'white-space:pre-wrap');return d;
 }
 const branch=x=>[x.branch,x.cmd?'CMD'+x.cmd:'',x.id!==''&&x.id!=null?'ID '+x.id:''].filter(Boolean).join(' · ');
 function start(){
  page(1,same?g[0]+' '+menu[0].branch:t[1]);
  if(same)el('b',entries.length+' '+t[entries.length===1?12:11]);
  const search=el('input','',dlg,'box-sizing:border-box;width:100%;padding:8px');search.type='search';search.placeholder=lang.diag_findfix||t[1];search.hidden=entries.length<6;
  const list=el('div','',dlg,'max-height:40vh;overflow:auto');
  const rows=entries.map(a=>{
    const x=a[0],name=x.field==='group'?[x.number,same?'':x.branch,x.member]:[branch(x),title(x)];
    return radio(list,name.filter(Boolean).join(' · '),picked===a,()=>{picked=a;current=a[0];forward.disabled=false});
  });
  const first=data?.plan;
  if(same&&first?.members)details(t[10],first.members.filter(n=>!first.missing.includes(n)).join(', ')||'—');
  const forward=nav(null,t[2],()=>open(current));
  search.oninput=()=>{rows.forEach(row=>row.hidden=!row.textContent.toLowerCase().includes(search.value.toLowerCase()));for(const row of rows)row.style.display=row.hidden?'none':'flex';forward.disabled=rows[entries.indexOf(picked)].hidden};
 }
 async function open(x){
  current=x;page(2,t[33]);
  try{
   data=await load(x);
   if(!dlg.open)return;
   if(!data?.plan||data.plan.pick!==x.pick)throw Error();
   action=null;item=null;choose();
  }catch(e){if(dlg.open){fail(e);dlg.close()}}
 }
 function choose(){
  const p=data.plan,group=p.field==='group',target=group||p.field==='target',choices=data.choices||[];
  page(2,[p.number,group?p.branch+' · '+p.member:branch(p)].filter(Boolean).join(' · ')||title(p));
  el('b',t[6]);const list=el('div');
  if(target){
   const empty=group&&p.members.length===p.missing.length;
   action=action||(group&&p.members.length>1?'remove':choices.length?'replace':group?'':'remove');
   const set=a=>{action=a;sync()};
   radio(list,group?t[7]:t[9],action==='remove',()=>set('remove'),group&&p.members.length===1);
   radio(list,t[8],action==='replace',()=>set('replace'),!choices.length);
   if(group&&p.missing.length>1)radio(list,g[3]+' ('+p.missing.length+')',action==='purge',()=>set('purge'),empty);
   if(empty)el('p',g[10]);if(!choices.length)el('p',g[11]);
   const panel=el('div'),search=el('input','',panel,'width:100%;box-sizing:border-box;padding:8px;margin:6px 0');search.type='search';search.placeholder=g[5];
   const select=el('select','',panel,'width:100%;max-width:100%;padding:6px');select.setAttribute('aria-label',t[45]);
   const note=el('div','',panel);
   const next=nav(start,t[5],review);
   function sync(){panel.hidden=action!=='replace';next.disabled=!action||(!panel.hidden&&!item);note.textContent=+item?.used?t[13]:item?.why||''}
   function filter(){
    select.replaceChildren(new Option(t[45],''));
    choices.forEach((c,i)=>{const label=[+c.preferred?'★':'',c.name,c.alias,c.type,c.room].filter(Boolean).join(' · ');if(label.toLowerCase().includes(search.value.toLowerCase()))select.add(new Option(label,i))});
    select.value=item?String(choices.indexOf(item)):'';sync();if(select.length===1)note.textContent=t[30];
   }
   search.oninput=()=>{item=null;filter()};select.onchange=()=>{item=choices[select.value]||null;sync()};filter();
  }else{
   el('p',p.field==='guided'?window.MSwitch_ReviewText(p):p.field==='storage'?lang.diag_storage_effect:p.field==='timer'?lang.diag_timer_review:t[47]);
   for(const [i,x] of picked.entries())radio(list,(picked.length>1?t[32]+' '+(i+1)+' · ':'')+title(x)+(x.after&&x.code!=='GRUPPE_UNGENUTZT'?' · '+x.after:''),x===current,()=>{current=x});
   nav(start,t[5],async()=>{if(current.pick===data.plan.pick)return review();page(2,t[33]);try{data=await load(current);if(data.plan.pick!==current.pick)throw Error();if(dlg.open)review()}catch(e){fail(e);dlg.close()}});
  }
 }
 function review(){
  const p=data.plan,group=p.field==='group',target=group||p.field==='target',c=action==='replace'?item:null;
  page(3,t[5]);el('b',[p.number,group?p.branch+' · '+p.member:branch(p)].filter(Boolean).join(' · ')||title(p));
  let before=p.before,after=p.after;
  if(group){
   const left=action==='purge'?p.members.filter(x=>!p.missing.includes(x)):p.members.flatMap(x=>x!==p.member?[x]:c?[c.name]:[]);
   if(!left.length)return choose();
   before=p.before;after=p.branch+'->'+left.join(',');
   el('p',action==='purge'?g[3]+' · '+p.missing.join(', '):c?t[44]+' '+c.name:t[7]);
  }else if(target){
   before=p.branch;
   if(c&&!c.newBranch){el('p',t[34]);nav(choose,t[3],()=>exit(null));return}
   after=c?c.newBranch:t[48];
   if(c&&before.split('-AbsCmd').pop()!==after.split('-AbsCmd').pop())el('p',t[49]);
  }else if(p.code==='GRUPPE_UNGENUTZT'){after=t[50]}
  for(const [label,value] of [[g[7],before],[g[8],after]]){
   el('div',label,dlg,'font-weight:bold;margin-top:10px');el('div',value??'—',dlg,'padding:9px;background:'+(label===g[7]?'#f4eee0':'#e5f2e3')+';white-space:pre-wrap');
  }
  if(+c?.used)el('p',t[13]);
  if(data.refs?.length)el('p',t[14]+' · '+data.refs.join(', '));
  if(data.commands)el('p',t[38]+' · '+[0,1].map(i=>'CMD'+(i+1)+' '+data.commands[i]+' '+(data.commands[i+2]||'')).join(' · '));
  if(p.field==='storage')el('p',lang.diag_storage_effect);
  const extra=[p.number,p.testLabel,p.code,p.rule&&t[39]+' '+p.rule,p.confidence!=null&&p.field!=='guided'?t[40]+' '+p.confidence+'/100':'',p.events&&p.events+' Events · '+p.bytes+' B'].filter(Boolean);
  if(extra.length){const d=details(t[46],extra.join('\n'));if(!group&&p.field!=='guided'&&(batch||!target&&p.field!=='storage'))btn(d,t[31],()=>exit({data,reject:true}))}
  el('small',g[13],dlg,'display:block;margin-top:12px');
  nav(choose,g[9],()=>{
   const proof=c?c.proof:action==='purge'?data.purgeProof:data.proof;
   const op=(target?action:'apply')+(batch?' '+proof:'')+(c?' '+c.name:'');
   if(batch&&!proof)return;
   exit({data,op});
  });
 }
 data=menu.initial;start();document.body.append(dlg);dlg.showModal();return result;
};
window.MSwitch_ReviewText=function(plan){
 const texts=window.MSwitch_UI_Texts||{};
 const key=plan.code;
 if(key==='CONFIG_IMPORT_TEMPORAER')return texts.diag_import_help;
 const family=key==='GRUPPE_UNGENUTZT'?'unused':key==='SNIPPET_DOPPELT'?'snippet':
   key==='DISTRIBUTOR_DOPPELT'?'route':key==='TIMER_FELD_DOPPELT'?'time':
   key==='ZWEIG_DOPPELT'?'branch':key.includes('_ID_')?'id':'command';
 return texts['diag_change_'+family]||key;
};

// Tatsächliche Skriptauswertung auf dieser Browserseite; kein Nachladen für Dateistatus.
if(typeof window!=="undefined"){
    window.MSwitch_LoadedAssets=window.MSwitch_LoadedAssets||Object.create(null);
    window.MSwitch_LoadedAssets['MSwitch_Web.js']=Date.now();
}

// Persistente Undo-/Redo-Historie: bestätigte POST-Operation mit geprüftem Stand.
function MSwitch_UndoHistoryOpen(box,open){
    const list=box?.querySelector('.msw-undo-list'),toggle=box?.querySelector('.msw-undo-toggle');
    if(!list||!toggle)return;
    list.hidden=!open;toggle.setAttribute('aria-expanded',String(open));toggle.textContent=toggle.textContent.replace(/[▾▴]$/,open?'▴':'▾');
}
window.MSwitch_UndoToggleHistory=function(button){const box=button.closest('.msw-header-undo'),list=box?.querySelector('.msw-undo-list');if(list)MSwitch_UndoHistoryOpen(box,list.hidden);};
window.MSwitch_UndoReplace=function(root,fresh){
    if(!root||!fresh)return;
    const old=root.querySelector('.msw-header-undo'),next=fresh.querySelector('.msw-header-undo');
    const anchor=root.querySelector('.msw-modern-native-overview')||root.querySelector('.msw-modern-header');
    if(!anchor||anchor.parentElement!==root)return;
    if(!next){old?.remove();return;}
    const open=old?.querySelector('.msw-undo-list')?.hidden===false;
    const copy=document.importNode(next,true);
    old?.remove();anchor.after(copy);MSwitch_UndoHistoryOpen(copy,open);
};
var mswUndoBusy=false,mswUndoRefreshPending=null;
window.MSwitch_UndoMove=async function(button,action){
    const box=button.closest('.msw-header-undo'),root=button.closest('#msw-modern-root');
    if(!box||!root||button.disabled||mswUndoBusy||mswUndoRefreshPending)return;
    const name=root.dataset.mswDevice,token=box.dataset.undoToken,cursor=Number(box.dataset.undoCursor);
    if(!name||!/^[a-f0-9]{64}$/.test(token)||!Number.isInteger(cursor))return;
    if(!['undo','redo','undoReset','undoGoto'].includes(action))return;
    const target=action==='undoGoto'?Number(button.dataset.undoTarget):action==='undoReset'?0:cursor+(action==='undo'?-1:1);
    const total=Number(box.dataset.undoTotal);
    if(!Number.isInteger(target)||target<0||target>total||(action==='undoGoto'&&target===cursor))return;
    if(MSwitch_Section_Conflict()){MSwitch_Section_Wait();return;}
    if(window.MSwitch_Modern_DirtyGroups?.().length){MSwitch_UI_Feedback('msw-section-status','Bitte ungespeicherte Eingaben zuerst speichern oder verwerfen.','warning',8000);return;}
    const prompt=action==='undoGoto'?'Konfigurationsstand '+target+' von '+total+' wiederherstellen?':action==='undoReset'?'Alle Rückwärts- und Vorwärtsschritte für „'+name+'“ endgültig löschen? Die aktuelle Konfiguration bleibt erhalten.':action==='redo'?'Nächsten Konfigurationsstand wiederherstellen?':'Letzte Konfigurationsänderung rückgängig machen?';
    mswUndoBusy=true;
    function note(message,retry){
        const current=root.querySelector('.msw-header-undo'),n=current?.querySelector('.msw-undo-note');if(!n)return;
        n.hidden=false;n.textContent=message;if(retry){const b=document.createElement('button');b.type='button';b.textContent='Ansicht erneut abrufen';b.onclick=retry;n.append(' ',b);}
    }
    const panels=Array.from(root.querySelectorAll('[data-msw-panel]:not([data-msw-panel="diagnosis"])')).map(p=>[p,p.inert]);
    function lock(on){panels.forEach(([p,old])=>p.inert=on||old);}
    function unlock(){lock(false);mswUndoBusy=false;box.removeAttribute('aria-busy');button.disabled=false;}
    async function refresh(verify=true){
        if(!mswUndoRefreshPending&&window.MSwitch_Modern_DirtyGroups?.().length){note("Bitte ungespeicherte Eingaben zuerst speichern.");return;}
        mswUndoBusy=true;lock(true);
        const x=window.scrollX,y=window.scrollY;
        try{
            const url=new URL(location.pathname,location.href);url.searchParams.set('detail',name);
            const response=await window.MSwitchTransport.request(url.href,{credentials:'same-origin',cache:'no-store'});
            if(!response.ok)throw Error('HTTP '+response.status);
            const fresh=new DOMParser().parseFromString(await response.text(),'text/html').getElementById('msw-modern-root');
            const history=fresh?.querySelector('.msw-header-undo');
            if(!history&&!verify&&fresh?.dataset.mswDevice===name){
                root.querySelector('.msw-header-undo')?.remove();mswUndoRefreshPending=null;unlock();
                MSwitch_UI_Feedback('msw-section-status','Undo ist nicht mehr aktiviert.','warning',7000);return;
            }
            if(!history||fresh.dataset.mswDevice!==name||(verify&&(Number(history.dataset.undoCursor)!==target||(action==='undoReset'&&Number(history.dataset.undoTotal)!==0))))throw Error('Neuer Undo-Stand nicht bestätigt');
            window.MSwitch_Modern_RefreshUndoPanels(fresh);
            mswUndoRefreshPending=null;window.scrollTo(x,y);note(!verify?'Ansicht aktualisiert.':action==='undoReset'?'Historie gelöscht.':'Konfiguration wiederhergestellt.');
            unlock();
        }catch(e){mswUndoRefreshPending=refresh;mswUndoBusy=false;
            note('Änderung gespeichert, Ansicht noch nicht aktualisiert: '+String(e.message).slice(0,120),()=>{if(!mswUndoBusy)refresh(false)});}
    }
    try{
        if(!await MSwitch_Dialog.ask(prompt,action==='undoReset'?{titleKey:'dialog_delete',actionKey:'dialog_delete'}:{titleKey:'dialog_undo',actionKey:'dialog_apply'})){unlock();return;}
        if(!box.isConnected||box.dataset.undoToken!==token||MSwitch_Section_Conflict(true)||window.MSwitch_Modern_DirtyGroups?.().length){unlock();return;}
        box.setAttribute('aria-busy','true');button.disabled=true;lock(true);
        MSwitch_LiveEventInvalidate();
        await window.MSwitch_AjaxWrite('set '+name+' '+action+' '+(action==='undoGoto'?target+' ':'')+token,'undo');
        mswUndoRefreshPending=refresh;
        await refresh();
    }catch(e){note('Undo nicht bestätigt: '+String(e.message).slice(0,180),()=>{if(!mswUndoBusy)refresh(false)});unlock();}
};

;window.MSwitch_BootModern=function(){
    const node=document.getElementById('msw-modern-root');
    if(!node || !node.mswBootArgs || node.mswBound)return;
    const style=document.getElementById('msw-static-theme');
    if(style){
        let sheet="#msw-modern-root {\n /* Vor dem JS-Themeabgleich die nativen Browser-/Umgebungsfarben nutzen. */\n --msw-bg:transparent; --msw-card:transparent; --msw-ink:currentColor; --msw-muted:currentColor;\n --msw-border:currentColor; --msw-accent:LinkText; --msw-soft:transparent;\n font-family:system-ui,-apple-system,BlinkMacSystemFont,\"Segoe UI\",sans-serif;\n color:var(--msw-ink); background:var(--msw-bg); padding:16px; border:1px solid var(--msw-border);\n border-radius:12px; box-sizing:border-box; font-size:14px; line-height:1.45; min-width:0;\n}\n/* Native Slider behalten das originale FHEMWEB-Boxmodell, auch nach dem Verschieben. */\n#msw-modern-root *:where(:not(.msw-modern-native-overview .slider, .msw-modern-native-overview .slider *)) {box-sizing:border-box}\n#msw-modern-root .msw-modern-header {display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap;margin-bottom:12px}\n#msw-modern-root .msw-modern-title {font-size:23px;font-weight:650;line-height:1.2}\n#msw-modern-root .msw-modern-sub {font-size:12px;color:var(--msw-muted);margin-top:5px}\n#msw-modern-root .msw-modern-header > div:first-child {flex:1 1 270px;min-width:0;overflow-wrap:anywhere}\n#msw-modern-root .msw-header-tools {display:flex;align-items:stretch;justify-content:flex-end;gap:7px;flex:0 1 auto;max-width:100%;margin-left:auto}\n#msw-modern-root .msw-header-config {\n appearance:none;box-sizing:border-box;min-height:44px;margin:0;border:1px solid var(--msw-border);border-radius:7px;\n font:inherit;line-height:1.2;background:var(--msw-card);color:var(--msw-ink);\n}\n#msw-modern-root .msw-header-config {display:flex;align-items:center;gap:9px;padding:7px 12px;text-align:left;cursor:pointer;min-width:0}\n#msw-modern-root .msw-header-config.is-installed {background:var(--msw-soft);color:var(--msw-accent);border-color:var(--msw-border)}\n#msw-modern-root .msw-header-config:hover {background:var(--msw-soft);border-color:var(--msw-accent)}\n#msw-modern-root .msw-header-config:focus-visible {outline:2px solid var(--msw-accent);outline-offset:2px}\n#msw-modern-root .msw-header-config-icon {font-size:24px;line-height:1;flex:0 0 auto}\n#msw-modern-root .msw-header-config-text {display:flex;flex-direction:column;align-items:flex-start;gap:3px;min-width:0}\n#msw-modern-root .msw-header-config-text strong {font-weight:650;font-size:13px}\n#msw-modern-root .msw-header-config-text small {font-size:10px;font-weight:400;overflow-wrap:anywhere}\n#msw-modern-root .msw-header-disabled {color:#b91c1c;background:#fef2f2;border:1px solid #fca5a5;border-radius:6px;padding:4px 8px;margin-top:7px;display:inline-block;font-size:12px;font-weight:650}\n#msw-modern-root .msw-header-disabled[hidden] {display:none!important}\n#msw-modern-root .msw-header-safemode {max-width:320px;min-width:0;background:color-mix(in srgb,var(--msw-card) 84%,#d89c2b);border-color:#b98525;color:var(--msw-ink)}\n#msw-modern-root .msw-header-safemode .msw-header-config-icon {color:#b98525}\n#msw-modern-root .msw-header-safemode[data-stage=\"1\"] {background:color-mix(in srgb,var(--msw-card) 84%,#dc5555);border-color:#b91c1c}\n#msw-modern-root .msw-header-safemode[data-stage=\"1\"] .msw-header-config-icon {color:#b91c1c}\n#msw-modern-root .msw-header-safemode:disabled {opacity:.7;cursor:wait}\n#msw-modern-root .msw-header-safe-error {color:#b91c1c;font-size:12px;max-width:300px;align-self:center}\n#msw-modern-root .msw-header-safe-error[hidden] {display:none!important}\n#msw-modern-root .msw-header-undo:disabled {opacity:.5;cursor:default}\n#msw-modern-root .msw-undo-history{min-width:0;max-width:100%;display:flex;flex-direction:column;gap:4px;overflow-wrap:anywhere;align-self:center}\n#msw-modern-root > .msw-undo-history{margin:0 0 12px}\n#msw-modern-root .msw-undo-buttons{display:flex;gap:5px;flex-wrap:nowrap;align-items:center}\n@media(max-width:720px){#msw-modern-root > .msw-undo-history{margin-bottom:8px}}\n#msw-modern-root .msw-undo-buttons button{min-height:32px;height:32px!important;box-sizing:border-box!important;display:inline-flex;align-items:center;justify-content:center;line-height:1.2;margin:0;font-size:13px;border:1px solid var(--msw-border);border-radius:6px;background:var(--msw-card);color:var(--msw-accent);padding:4px 10px;cursor:pointer;white-space:nowrap}\n#msw-modern-root .msw-undo-buttons .msw-undo-clear svg{width:16px!important;height:16px!important;max-width:16px!important;max-height:16px!important;display:block;margin:0;padding:0}#msw-modern-root .msw-undo-buttons button.msw-undo-clear{flex:0 0 36px;color:#a43429;padding:0 6px}#msw-modern-root .msw-undo-buttons button.msw-undo-clear:hover:not(:disabled){background:#ffe9e4}@media(max-width:720px){#msw-modern-root .msw-undo-buttons button.msw-undo-clear{flex-basis:44px}}\n#msw-modern-root .msw-undo-buttons button:disabled{opacity:.5;cursor:default}\n#msw-modern-root .msw-undo-history small{display:block;font-size:11px}\n#msw-modern-root .msw-undo-history ol{list-style:none;padding:0;margin:6px 0;max-height:32vh;overflow:auto}\n#msw-modern-root .msw-undo-history li{padding:5px 0;border-bottom:1px solid var(--msw-border)}\n#msw-modern-root .msw-undo-history li:last-child{border-bottom:0}\n#msw-modern-root .msw-undo-history li small{padding:2px 7px}\n#msw-modern-root .msw-undo-entry{display:block;width:100%;text-align:left;white-space:normal;overflow-wrap:anywhere;min-height:32px;font:inherit;color:var(--msw-accent);background:var(--msw-card);border:1px solid var(--msw-border);border-radius:5px;padding:5px 7px;cursor:pointer}\n#msw-modern-root .msw-undo-entry[aria-current=\"step\"]{background:var(--msw-soft);color:var(--msw-ink);border-color:var(--msw-accent);cursor:default;opacity:1}\n#msw-modern-root .msw-undo-entry:disabled:not([aria-current]){opacity:.55;cursor:default}\n@media(max-width:720px){#msw-modern-root .msw-undo-entry{min-height:44px}}\n#msw-modern-root .msw-undo-list{padding:8px;border:1px solid var(--msw-border);border-radius:7px;background:var(--msw-card)}\n#msw-modern-root .msw-undo-list[hidden],#msw-modern-root .msw-undo-note[hidden]{display:none!important}\n#msw-modern-root .msw-undo-note{font-size:12px;max-width:100%;overflow-wrap:anywhere}\n#msw-modern-root .msw-undo-note button{min-height:32px;font-size:12px;border:1px solid var(--msw-border);border-radius:6px;background:var(--msw-card);color:var(--msw-accent);padding:4px 10px;cursor:pointer;margin-top:4px}\n@media(max-width:720px){#msw-modern-root .msw-undo-note button{min-height:44px}}\n@media(max-width:720px){#msw-modern-root .msw-undo-buttons button{min-height:44px;height:44px!important;flex:1 1 0}#msw-modern-root .msw-undo-buttons .msw-undo-toggle{flex:2 1 0}#msw-modern-root .msw-undo-history{width:100%;align-self:auto}}\n#msw-modern-root .msw-header-dirty {background:color-mix(in srgb,var(--msw-card) 86%,#d89c2b);border-color:#b98525;color:var(--msw-ink)}\n#msw-modern-root .msw-header-dirty .msw-header-config-icon {color:#b98525}\n#msw-modern-root .msw-header-dirty[hidden] {display:none!important}\n/* Nur sichtbare Kopfleisten-Buttons nehmen Platz ein. Rueckmeldungen\n   schweben ausserhalb des Layouts; keine reservierten Leerfelder. */\n#msw-modern-root .msw-header-eventsave {flex:0 1 auto;max-width:300px;min-width:0}\n#msw-modern-root .msw-header-eventsave strong {overflow-wrap:anywhere}\n#msw-modern-root .msw-header-eventsave:disabled {opacity:.75;cursor:wait}\n#msw-modern-root .msw-header-tools > [hidden] {display:none!important}\n#msw-modern-root #msw-header-config-service[aria-busy=\"true\"] {cursor:wait;opacity:.85}\n#msw-modern-root .msw-header-eventsave-status[hidden] {display:none!important}\n#msw-modern-root .msw-header-tools {flex-wrap:wrap}\n@media (max-width:720px) {\n /* Handyansicht: nur sichtbare Buttons kompakt umbrechen. */\n #msw-modern-root .msw-modern-header {gap:5px;margin-bottom:8px;align-items:flex-start}\n #msw-modern-root .msw-modern-header > div:first-child {flex:1 1 100%}\n #msw-modern-root .msw-modern-title {font-size:19px;line-height:1.15}\n #msw-modern-root .msw-modern-sub {font-size:10px;line-height:1.3;margin-top:3px}\n #msw-modern-root .msw-header-tools {display:flex;flex-wrap:wrap;justify-content:flex-start;gap:5px;flex:1 1 100%;width:100%;margin-left:0;max-width:100%;align-items:stretch}\n #msw-modern-root .msw-header-config {flex:0 1 auto;max-width:100%;min-height:44px;padding:4px 6px;gap:5px;line-height:1.15}\n #msw-modern-root .msw-header-config-icon {font-size:18px}\n #msw-modern-root .msw-header-config-text {gap:2px}\n #msw-modern-root .msw-header-config-text strong {font-size:11px;overflow-wrap:anywhere}\n #msw-modern-root .msw-header-config-text small {font-size:9px;line-height:1.15}\n #msw-modern-root .msw-header-eventsave {max-width:100%;min-width:0}\n #msw-modern-root .msw-header-undo {font-size:11px}\n #msw-modern-root .msw-header-disabled {font-size:10px;margin-top:3px;padding:3px 5px}\n}\n/* Die Anzeige folgt exakt der bestehenden mobilen CSS-Breakpoint-Grenze. */\n#msw-modern-root .msw-mobile-help-notice {display:none;flex-basis:100%;font-size:12px;color:var(--msw-muted);padding:4px 0;}\n@media (max-width:900px), (pointer:coarse) {#msw-modern-root .msw-mobile-help-notice {display:block}}\n@media (max-width:720px) {#msw-modern-root .msw-mobile-help-notice {font-size:10px;line-height:1.3;padding:1px 0;}}\n#msw-modern-root .msw-view-mobile {display:none!important}\n#msw-modern-root .msw-view-desktop {display:inline}\n@media (max-width:720px) {\n #msw-modern-root .msw-view-mobile {display:inline!important}\n #msw-modern-root .msw-view-desktop {display:none!important}\n}\n#msw-modern-root .msw-modern-stats {display:flex;flex-wrap:wrap;gap:8px;margin-bottom:14px}\n#msw-modern-root .msw-modern-stat {background:var(--msw-card);border:1px solid var(--msw-border);border-radius:8px;padding:8px 13px;flex:1 1 115px;min-width:0}\n#msw-modern-root .msw-modern-stat span {display:block;color:var(--msw-muted);font-size:12px}\n#msw-modern-root .msw-modern-stat strong {font-size:20px;font-weight:650;overflow-wrap:anywhere;display:block}\n#msw-modern-root .msw-modern-stat [data-msw-runtime-detail] {min-height:1.35em;overflow-wrap:anywhere;margin-top:3px}\n#msw-modern-root .msw-modern-stat [data-msw-runtime-detail][hidden]{display:none!important}\n@media(max-width:720px){\n #msw-modern-root .msw-modern-stats{gap:6px;margin-bottom:8px;align-items:stretch}\n #msw-modern-root .msw-modern-stat{padding:7px 9px;min-height:0;flex:1 1 0}\n #msw-modern-root .msw-modern-stat span{font-size:12px;line-height:1.25}\n #msw-modern-root .msw-modern-stat strong{font-size:16px;line-height:1.25;margin-top:3px}\n #msw-modern-root .msw-modern-stat [data-msw-runtime-detail]{min-height:0}\n}\n#msw-modern-root .msw-modern-tabs {display:flex;gap:5px;flex-wrap:wrap;padding:4px;background:var(--msw-card);border:1px solid var(--msw-border);border-radius:9px;margin-bottom:14px}\n#msw-modern-root .msw-modern-tabs button {flex:1 1 auto;padding:9px 14px;border:1px solid transparent;border-radius:6px;color:var(--msw-muted);background:transparent;font:inherit;cursor:pointer}\n#msw-modern-root .msw-modern-tabs button[aria-pressed=\"true\"] {color:var(--msw-accent);background:var(--msw-soft);border-color:var(--msw-border);font-weight:600}\n/* Sammelbutton: bewusst schmal und links vor den eigentlichen Ansichts-Tabs. */\n#msw-modern-root .msw-modern-tabs button.msw-tab-lock-all {\n flex:0 0 auto;min-width:48px;display:inline-flex;flex-direction:column;\n align-items:center;justify-content:center;gap:4px;padding:4px 8px;\n margin-inline-end:3px;border-color:var(--msw-border);background:var(--msw-bg);\n font-size:11px;line-height:1.2;font-weight:500;user-select:none;\n}\n#msw-modern-root .msw-modern-tabs button.msw-tab-lock-all * {pointer-events:none}\n#msw-modern-root .msw-modern-tabs button.msw-tab-lock-all:not([aria-pressed=\"true\"]):hover {background:var(--msw-soft)}\n#msw-modern-root .msw-modern-tabs button.msw-tab-lock-all[aria-pressed=\"true\"] {\n color:var(--msw-card);background:var(--msw-accent);border-color:var(--msw-accent);\n}\n#msw-modern-root .msw-modern-tabs button.msw-tab-lock-all:focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}\n#msw-modern-root .msw-modern-tabs button.msw-tab-lock-all:disabled {opacity:.55;cursor:default}\n/* Gesperrte Tabs bleiben neben dem jeweils aktiven Bereich sichtbar. */\n#msw-modern-root .msw-modern-tabs button[data-msw-tab] {position:relative;user-select:none;padding-inline:38px}\n#msw-modern-root .msw-modern-tabs button[data-msw-tab][data-msw-locked=\"true\"] {\n color:var(--msw-accent);background:var(--msw-soft);\n background:color-mix(in srgb,var(--msw-accent) 20%,var(--msw-card));\n border-color:var(--msw-accent);box-shadow:inset 0 0 0 1px var(--msw-accent);font-weight:650;\n}\n/* Kleiner, sprachneutraler Doppelklick-Hinweis. Das Schloss ist bewusst\n   monochrom und liegt rechts, ohne die zentrierte Tab-Beschriftung zu verschieben. */\n#msw-modern-root .msw-tab-lock-hint {\n position:absolute;inset-inline-end:9px;top:50%;transform:translateY(-50%);\n display:inline-flex;align-items:center;gap:4px;pointer-events:none;\n font-size:10px;font-weight:400;line-height:1;color:inherit;opacity:.60;\n}\n#msw-modern-root .msw-tab-lock-icon {\n position:relative;display:inline-block;width:10px;height:7px;\n margin-top:4px;border:1px solid currentColor;border-radius:2px;\n}\n#msw-modern-root .msw-tab-lock-icon::before {\n content:\"\";position:absolute;box-sizing:border-box;width:6px;height:5px;\n top:-5px;left:1px;border:1px solid currentColor;border-bottom:0;\n border-radius:4px 4px 0 0;transform-origin:right bottom;transform:rotate(25deg);\n}\n#msw-modern-root [data-msw-locked=\"true\"] .msw-tab-lock-hint {opacity:.85}\n#msw-modern-root [data-msw-locked=\"true\"] .msw-tab-lock-icon::before {transform:none}\n@media (max-width:480px) {\n #msw-modern-root .msw-modern-tabs button[data-msw-tab] {padding-inline:34px}\n #msw-modern-root .msw-tab-lock-hint {inset-inline-end:6px}\n}\n#msw-modern-root .msw-modern-tab-off,#msw-modern-root [data-msw-tab][hidden] {display:none!important}\n#msw-modern-root .msw-modern-section {margin-bottom:10px;min-width:0}\n#msw-modern-root .msw-modern-card {background:var(--msw-card);border:1px solid var(--msw-border);border-radius:9px;padding:12px;min-width:0;overflow-x:auto}\n#msw-modern-root .msw-modern-section-title {font-size:15px;font-weight:650;margin:0 0 10px;color:var(--msw-ink)}\n#msw-modern-root .msw-modern-heading-row {display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap;margin-bottom:10px}\n#msw-modern-root .msw-modern-heading-row .msw-modern-section-title {margin:0}\n#msw-modern-root table.block {background:transparent;color:inherit;max-width:100%;border:0}\n#msw-modern-root table.block tr.even,#msw-modern-root table.block tr.odd {background:transparent}\n#msw-modern-root table.block > tbody > tr > td {padding:5px 6px}\n#msw-modern-root input[type=\"button\"],#msw-modern-root button.msw-modern-control {\n font:inherit;font-size:12px;line-height:1.3;border-radius:5px;border:1px solid var(--msw-border);\n background:var(--msw-card);color:var(--msw-ink);padding:5px 8px;cursor:pointer;\n}\n#msw-modern-root input[type=\"button\"]:hover,#msw-modern-root button.msw-modern-control:hover {background:var(--msw-soft)}\n#msw-modern-root #mswitch-id-filter input[type=\"button\"][aria-pressed=\"true\"] {\n background-color:var(--msw-soft)!important;\n background-color:color-mix(in srgb,currentColor 14%,var(--msw-card))!important;\n}\n#msw-modern-root input[type=\"button\"]:disabled,#msw-modern-root button.msw-modern-control:disabled {opacity:.55;cursor:default}\n#msw-modern-root input[type=\"text\"],#msw-modern-root select,#msw-modern-root textarea {\n font:inherit;font-size:13px;border:1px solid var(--msw-border);border-radius:5px;padding:4px 6px;\n color:var(--msw-ink);background:var(--msw-card);max-width:100%;\n}\n/* zentrale Gestaltung aller Speicherbuttons.\n   Eindeutige IDs bzw. formsubmit verwenden, unabhaengig von Sprache und Position.\n   Auch die Speicherbuttons bei ungesicherten Aktionen behalten ihre Funktion,\n   ihren Hinweistext und ihre bisherige Sichtbarkeitssteuerung. */\n#msw-modern-root input[type=\"button\"]:is(#aw_trig,#aw_md,#aw_dist,#aw_dev,#aw_new_dev,[onclick*=\"formsubmit(\"]) {\n background:var(--msw-accent)!important;color:var(--msw-card)!important;\n border-color:var(--msw-accent)!important;padding:8px 14px;font-weight:600;\n max-width:100%;\n}\n#msw-modern-root input[type=\"button\"]:is(#aw_trig,#aw_md,#aw_dist,#aw_dev,#aw_new_dev,[onclick*=\"formsubmit(\"]):not(:disabled):hover {filter:brightness(.93)}\n#msw-modern-root input[type=\"button\"]:is(#aw_trig,#aw_md,#aw_dist,#aw_dev,#aw_new_dev,[onclick*=\"formsubmit(\"]):focus-visible {outline:2px solid var(--msw-accent);outline-offset:2px}\n@media(max-width:720px) {\n #msw-modern-root input[type=\"button\"]:is(#aw_trig,#aw_md,#aw_dist,#aw_dev,#aw_new_dev,[onclick*=\"formsubmit(\"]) {min-height:44px;font-size:14px;white-space:normal}\n}\n#msw-modern-root .msw-modern-actions {min-width:0}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] {\n background:var(--msw-card);border:1px solid var(--msw-border);border-radius:9px;padding:10px;margin:0 0 9px;\n overflow-x:auto;min-width:0;\n}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table {width:100%;border-collapse:separate}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table > tbody > tr:first-child {display:flex;flex-wrap:wrap;align-items:center;gap:5px;min-width:0}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table > tbody > tr:first-child > td {white-space:normal!important;text-align:left;overflow-wrap:anywhere;min-width:0;max-width:100%;padding:4px 0}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table > tbody > tr:first-child > td:first-child {flex:1 1 100%;font-size:15px;font-weight:600}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table > tbody > tr:first-child > td:nth-child(2) {flex:1 1 auto}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table > tbody > tr:first-child > td:nth-child(3) {flex:1 1 auto;font-size:12px;color:var(--msw-muted)}\n#msw-modern-root .msw-modern-actions > div.msw-modern-card-ready:not(.msw-modern-expanded) > table > tbody > tr:first-child > td:nth-child(3) {display:none!important}\n#msw-modern-root .msw-modern-id-badge {display:inline-block;margin-left:10px;padding:2px 8px;border:1px solid currentColor;border-radius:12px;font-size:12px;font-weight:600;white-space:nowrap;vertical-align:middle}\n#msw-modern-root .msw-modern-actions tr[name$=\"-PLAIN\"] > td > table {width:100%;table-layout:fixed;border-spacing:5px}\n#msw-modern-root .msw-modern-actions tr[name$=\"-PLAIN\"] > td > table > tbody {display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:7px}\n#msw-modern-root .msw-modern-actions tr[name$=\"-PLAIN\"] > td > table > tbody > tr {display:block;min-width:0}\n#msw-modern-root .msw-modern-actions tr[name$=\"-PLAIN\"] > td > table > tbody > tr > td {display:block;background:var(--msw-bg);padding:8px;border-radius:6px;white-space:pre-wrap;overflow-wrap:anywhere;font-size:13px}\n#msw-modern-root .msw-modern-actions table[data-msw-details] {background:var(--msw-card);border:1px solid var(--msw-border);border-radius:7px;margin-bottom:10px}\n#msw-modern-root .msw-modern-device-details > summary,\n#msw-modern-root .msw-modern-branch-details > summary,\n#msw-modern-root .msw-modern-distributor-details > summary,\n#msw-modern-root .msw-modern-trigger-details > summary {cursor:pointer;font-weight:650;color:var(--msw-accent);padding:5px 0}\n/* Nur der Reiterkopf erhaelt einen dezenten Farbton, nicht das Formular. */\n#msw-modern-root .msw-section-status {float:right; margin-inline-start:8px; color:var(--msw-section-color); opacity:var(--msw-section-opacity); font-size:.8em; font-weight:400; white-space:nowrap;}\n#msw-modern-root details:not([data-msw-configured=\"1\"]) > summary > .msw-section-status {display:none;}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber]:has(> table.msw-branch-editor) {container-type:inline-size;height:auto!important;max-height:none!important;overflow:visible!important;position:relative;clear:both;box-sizing:border-box}\n/* Ausgeklappte Zweiginhalte im normalen Layoutfluss anzeigen; verborgene Zeilen erhalten. */\n#msw-modern-root .msw-branch-editor, #msw-modern-root .msw-branch-editor > tbody, #msw-modern-root .msw-branch-editor > tbody > tr, #msw-modern-root .msw-branch-editor > tbody > tr > td, #msw-modern-root .msw-branch-editor .msw-branch-cmd, #msw-modern-root .msw-branch-editor .msw-branch-repeat-fields {height:auto!important;max-height:none!important;box-sizing:border-box;}\n#msw-modern-root .msw-branch-editor > tbody > tr > td {float:none;position:relative;}\n#msw-modern-root .msw-branch-editor .msw-branch-repeat-fields {margin-bottom:4px;}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber]:has(> table.msw-branch-editor)::after {content:\"\";display:block;clear:both;}\n#msw-modern-root .msw-branch-editor {width:100%;table-layout:fixed;max-width:100%}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:first-child {padding-bottom:6px;min-width:0}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(2) {display:flex;align-items:center;gap:4px;flex-wrap:wrap;flex:1 1 340px}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {display:flex;align-items:center;justify-content:flex-start;gap:6px;flex-wrap:nowrap;flex:1 1 620px;min-width:0}\n#msw-modern-root .msw-branch-editor .msw-branch-kv {display:flex;align-items:center;gap:4px;padding:4px 6px;border:1px solid var(--msw-border);border-radius:6px;background:var(--msw-bg);min-width:0;flex:0 1 auto;font-size:12px;color:var(--msw-muted)}\n#msw-modern-root .msw-branch-editor .msw-branch-kv select {min-height:30px;min-width:42px;width:auto;flex:0 0 auto;background:var(--msw-card)}\n#msw-modern-root .msw-branch-editor > tbody > tr[name$=\"-EDIT\"] > td {min-width:0;max-width:100%;padding:0 3px;white-space:normal!important;overflow-wrap:anywhere}\n/* Die alten Trennzeilen bleiben fuer showedit erhalten, nur die Linie entfaellt. */\n#msw-modern-root .msw-branch-editor > tbody > tr.msw-branch-divider > td {padding:3px 0}\n#msw-modern-root .msw-branch-editor .msw-branch-divider hr {margin:0;height:1px;border:0;background:transparent}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd {display:block;width:100%;max-width:100%;min-width:0;background:var(--msw-bg);border:1px solid var(--msw-border);border-radius:8px;padding:10px;border-spacing:0}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody {display:grid;gap:6px;min-width:0;width:100%}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr {display:grid;grid-template-columns:auto minmax(0,1fr);gap:0 6px;align-items:center;min-width:0;max-width:100%}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:first-child {display:block}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr > td {padding:0;white-space:normal!important;min-width:0;max-width:100%;vertical-align:middle;overflow-wrap:anywhere}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr > td:nth-child(2) {width:100%!important;height:auto!important;min-width:0}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr > td:first-child:empty {display:none}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:not(:first-child):has(>td:first-child:empty) {grid-template-columns:0 minmax(0,1fr);column-gap:0}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:not(:first-child):has(>td:first-child:empty) > td:nth-child(2) {grid-column:2}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr > td:nth-child(n+3) {grid-column:2;min-width:0;max-width:100%}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd .msw-branch-cmd-title {display:block;padding:7px 10px;border-radius:5px;background:var(--msw-soft);color:var(--msw-accent);font-size:14px;font-weight:650;margin-bottom:3px}\n#msw-modern-root .msw-branch-editor .msw-branch-caption,\n#msw-modern-root .msw-branch-editor .msw-branch-field > span {display:block;font-size:12px;color:var(--msw-muted);font-weight:600;line-height:1.35;overflow-wrap:anywhere}\n#msw-modern-root .msw-branch-editor .msw-branch-field {display:flex;flex:1 1 150px;flex-direction:column;gap:4px;min-width:0;max-width:100%;align-items:stretch}\n#msw-modern-root .msw-branch-editor .msw-branch-field.msw-branch-kind {flex:2 1 300px}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd :is(input[type=\"text\"],input[type=\"\"],input:not([type]),select,textarea),\n#msw-modern-root .msw-branch-editor .msw-branch-repeat :is(input[type=\"text\"],select) {min-height:34px;max-width:100%;min-width:0;background:var(--msw-card);padding:6px 9px;border-radius:5px}\n#msw-modern-root .msw-branch-editor .msw-branch-field :is(input,select) {width:100%!important;min-width:0;max-width:100%}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd textarea {width:100%!important;min-height:120px;resize:vertical;font-family:ui-monospace,SFMono-Regular,Consolas,monospace}\n#msw-modern-root .msw-branch-editor .msw-branch-cond > td:nth-child(2) {display:flex;flex-direction:column;gap:4px}\n#msw-modern-root .msw-branch-editor .msw-branch-cond input[type=\"text\"] {width:100%!important}\n#msw-modern-root .msw-branch-editor .msw-branch-time > td:nth-child(2),\n#msw-modern-root .msw-branch-editor .msw-branch-test > td:nth-child(2) {display:flex;align-items:flex-end;flex-wrap:wrap;gap:6px}\n#msw-modern-root .msw-branch-editor .msw-branch-test:not(:has(input:not([type=\"hidden\"]):not([hidden]),select:not([hidden]),textarea:not([hidden]))) {display:none}\n#msw-modern-root .msw-branch-editor .msw-branch-exit:not(:has(input[type=\"checkbox\"]:not([hidden]))) {display:none}\n#msw-modern-root .msw-branch-editor .msw-branch-tick {display:flex;align-items:center;gap:6px;min-width:0;max-width:100%;font-size:13px;font-weight:500;overflow-wrap:anywhere}\n#msw-modern-root .msw-branch-editor input[type=\"checkbox\"] {accent-color:var(--msw-accent);width:17px;height:17px;flex:0 0 auto;margin:3px 0}\n/* Normale Device-Befehle: die Original-TDs fuer Text/Widget werden nicht ersetzt. */\n#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table {display:block;width:100%;max-width:100%;min-width:0;border-spacing:0}\n#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody {display:block;min-width:0;width:100%}\n#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr {display:flex;flex-wrap:wrap;align-items:flex-end;gap:6px;min-width:0}\n#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr > td {min-width:0;max-width:100%;width:auto!important;padding:0;white-space:normal!important;overflow-wrap:anywhere;flex:0 1 auto}\n#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr > td:first-child {display:flex;flex-direction:column;gap:4px;flex:0 1 220px}\n#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr > td:is([id$=\"_on_sel\"],[id$=\"_off_sel\"],[id$=\"_on_sel_widget\"],[id$=\"_off_sel_widget\"]):has(input:not([type=\"hidden\"]):not([hidden]),select,textarea) {flex:1 1 200px}\n#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr > td :is(input[type=\"text\"],select,textarea) {max-width:100%;min-width:0}\n/* MSW_DEVICE_TIME: native Stunden- und Minutenregler nur im offenen Zeitfeld. */\n:is(#msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]),#content .msw-native-command-card) .time_widget:has(> .timeSlider) {\n  display:grid!important;grid-template-columns:minmax(0,1fr) auto;align-items:center;\n  gap:8px;min-width:0;width:100%;max-width:100%;box-sizing:border-box;\n}\n:is(#msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]),#content .msw-native-command-card) .time_widget:has(> .timeSlider) > input[type=text] {\n  grid-column:1;min-width:0;width:100%!important;max-width:100%;box-sizing:border-box;text-align:center;margin:0!important;\n}\n:is(#msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]),#content .msw-native-command-card) .time_widget:has(> .timeSlider) > input[type=button] {\n  grid-column:2;width:36px!important;min-height:36px;margin:0!important;padding:0!important;\n}\n:is(#msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]),#content .msw-native-command-card) div.time_widget > .timeSlider {\n  grid-column:1/-1;display:grid!important;grid-template-columns:minmax(0,1fr);\n  width:100%;min-width:0;gap:10px;padding:4px 0;\n}\n:is(#msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]),#content .msw-native-command-card) div.time_widget > .timeSlider > br {display:none!important}\n:is(#msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]),#content .msw-native-command-card) div.time_widget > .timeSlider > div {\n  display:block!important;float:none!important;min-width:0;width:100%;margin:0;\n}\n:is(#msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]),#content .msw-native-command-card) div.time_widget > .timeSlider .slider {\n  position:relative;display:block!important;float:none!important;box-sizing:border-box;\n  width:100%!important;min-width:0!important;max-width:100%;height:30px;margin:0!important;padding:0;\n  background:var(--msw-soft,#8882);border-radius:5px;\n}\n:is(#msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]),#content .msw-native-command-card) div.time_widget > .timeSlider .handle {\n  position:absolute;top:50%;transform:translateY(-50%);box-sizing:border-box;\n  width:44px;height:28px;display:grid;place-items:center;line-height:1;margin:0;padding:0;\n  background:var(--msw-card,Canvas);color:var(--msw-ink,CanvasText);border:2px solid var(--msw-accent,currentColor);border-radius:5px;\n}\n/* MSW_BRANCH_WIDGET_LAYOUT: native slider height and right-aligned mode switch. */\n#msw-modern-root .msw-branch-editor .msw-branch-command td:has(> input[id$=\"_sel_but\"]) {margin-left:auto;align-self:flex-end;text-align:right;white-space:nowrap!important}\n#msw-modern-root .msw-branch-editor .msw-branch-command input[id$=\"_sel_but\"] {min-height:34px;padding:5px 12px;border-radius:6px;border:1px solid var(--msw-border);background:var(--msw-card);color:var(--msw-accent);cursor:pointer}\n#msw-modern-root .msw-branch-editor .msw-branch-command td[id$=\"_sel_widget\"]:has(.slider) {min-height:34px;flex:1 1 200px;align-self:flex-end}\n#msw-modern-root .msw-branch-editor .msw-branch-command .slider {box-sizing:content-box;min-height:24px}\n#msw-modern-root .msw-branch-editor .msw-branch-command .slider .handle {box-sizing:content-box;min-height:20px;line-height:20px;padding-top:0;padding-bottom:0}\n#msw-modern-root .msw-branch-editor .msw-branch-repeat-fields:has(input:not([type=\"hidden\"]):not([hidden])) {display:flex;align-items:flex-end;gap:8px;flex-wrap:wrap;background:var(--msw-bg);border:1px solid var(--msw-border);border-radius:8px;padding:10px!important;height:auto!important}\n#msw-modern-root .msw-branch-editor .msw-branch-repeat-fields:not(:has(input:not([type=\"hidden\"]):not([hidden]))) {display:none}\n#msw-modern-root .msw-branch-editor .msw-branch-repeat .msw-branch-field {flex:1 1 180px}\n#msw-modern-root .msw-branch-editor .msw-branch-repeat .msw-branch-tick {flex:1 1 250px;min-height:34px}\n#msw-modern-root .msw-branch-editor :is(input,select,textarea):focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}\n@container (max-width:620px) {\n #msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {justify-content:flex-start;flex-basis:100%}\n #msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(2) {flex-basis:100%}\n #msw-modern-root .msw-branch-editor .msw-branch-cmd {padding:8px}\n #msw-modern-root .msw-branch-editor .msw-branch-field,\n #msw-modern-root .msw-branch-editor .msw-branch-field.msw-branch-kind,\n #msw-modern-root .msw-branch-editor .msw-branch-repeat .msw-branch-field,\n #msw-modern-root .msw-branch-editor .msw-branch-repeat .msw-branch-tick {flex:1 1 100%}\n #msw-modern-root .msw-branch-editor .msw-branch-cmd :is(input[type=\"text\"],input[type=\"\"],input:not([type]),select,textarea),\n #msw-modern-root .msw-branch-editor .msw-branch-repeat :is(input[type=\"text\"],select),\n #msw-modern-root .msw-branch-editor .msw-branch-kv select {font-size:16px;min-height:44px}\n #msw-modern-root .msw-branch-editor input[type=\"button\"] {min-height:44px;max-width:100%;white-space:normal}\n #msw-modern-root .msw-branch-editor .msw-branch-tick {min-height:44px}\n #msw-modern-root .msw-branch-editor input[type=\"checkbox\"] {width:22px;height:22px}\n}\n@media(max-width:720px) {\n #msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {justify-content:flex-start;flex-basis:100%}\n #msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(2) {flex-basis:100%}\n #msw-modern-root .msw-branch-editor .msw-branch-field,\n #msw-modern-root .msw-branch-editor .msw-branch-field.msw-branch-kind,\n #msw-modern-root .msw-branch-editor .msw-branch-repeat .msw-branch-field,\n #msw-modern-root .msw-branch-editor .msw-branch-repeat .msw-branch-tick {flex:1 1 100%}\n #msw-modern-root .msw-branch-editor .msw-branch-cmd :is(input[type=\"text\"],input[type=\"\"],input:not([type]),select,textarea),\n #msw-modern-root .msw-branch-editor .msw-branch-repeat :is(input[type=\"text\"],select),\n #msw-modern-root .msw-branch-editor .msw-branch-kv select {font-size:16px;min-height:44px}\n #msw-modern-root .msw-branch-editor input[type=\"button\"] {min-height:44px;max-width:100%;white-space:normal}\n #msw-modern-root .msw-branch-editor .msw-branch-tick {min-height:44px}\n #msw-modern-root .msw-branch-editor input[type=\"checkbox\"] {width:22px;height:22px}\n}\n#msw-modern-root .msw-branch-editor .msw-branch-kv > span {min-width:0;overflow-wrap:anywhere}\n@container (max-width:560px) {\n #msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {flex-basis:100%;flex-wrap:wrap}\n #msw-modern-root .msw-branch-editor .msw-branch-kv {flex:0 0 calc((100% - 6px)/2);max-width:calc((100% - 6px)/2);justify-content:space-between}\n}\n@container (max-width:300px) {\n #msw-modern-root .msw-branch-editor .msw-branch-kv {flex-basis:100%;max-width:100%}\n}\n@media(max-width:560px) {\n #msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {flex-basis:100%;flex-wrap:wrap}\n #msw-modern-root .msw-branch-editor .msw-branch-kv {flex:0 0 calc((100% - 6px)/2);max-width:calc((100% - 6px)/2);justify-content:space-between}\n}\n@media(max-width:300px) {\n #msw-modern-root .msw-branch-editor .msw-branch-kv {flex-basis:100%;max-width:100%}\n}\n#msw-modern-root .msw-branch-editor button.msw-branch-title-toggle {\n display:inline-flex;align-items:baseline;gap:7px;max-width:100%;min-width:0;\n background:transparent;border:0;border-radius:4px;padding:4px 0;color:inherit;\n font:inherit;font-weight:650;text-align:left;cursor:pointer;vertical-align:middle;\n}\n#msw-modern-root .msw-branch-editor button.msw-branch-title-toggle::before {\n content:\"\";display:inline-block;width:0;height:0;flex:0 0 auto;\n border-top:4px solid transparent;border-bottom:4px solid transparent;border-left:6px solid var(--msw-accent);\n transform:translateY(-1px);\n}\n#msw-modern-root .msw-branch-editor button.msw-branch-title-toggle[aria-expanded=\"true\"]::before {transform:translateY(-1px) rotate(90deg)}\n#msw-modern-root .msw-branch-editor button.msw-branch-title-toggle > .mswitch-id-title {min-width:0;overflow-wrap:anywhere;white-space:normal}\n#msw-modern-root .msw-branch-editor button.msw-branch-title-toggle:focus-visible {outline:2px solid var(--msw-accent);outline-offset:3px}\n#msw-modern-root .msw-branch-editor button.msw-branch-title-toggle:disabled {opacity:.55;cursor:default}\n#msw-modern-root .msw-branch-editor .msw-branch-title-ready .mswitch-id-title,\n#msw-modern-root .msw-branch-editor .msw-branch-title-ready .msw-modern-id-badge {cursor:pointer}\n/* Das Original bleibt im DOM und fuer alte JS-Abfragen/Click-Handler erreichbar. */\n#msw-modern-root .msw-branch-editor input.msw-branch-edit-proxy {\n position:absolute!important;width:1px!important;height:1px!important;min-width:1px!important;min-height:1px!important;\n max-width:1px!important;max-height:1px!important;padding:0!important;margin:-1px!important;border:0!important;\n overflow:hidden!important;clip:rect(0,0,0,0)!important;clip-path:inset(50%)!important;opacity:0!important;pointer-events:none!important;\n}\n@container (max-width:620px) {\n #msw-modern-root .msw-branch-editor button.msw-branch-title-toggle {min-height:44px;align-items:center;padding:8px 0}\n}\n@media (max-width:720px) {\n #msw-modern-root .msw-branch-editor button.msw-branch-title-toggle {min-height:44px;align-items:center;padding:8px 0}\n}\n#msw-modern-root .msw-modern-debug-details,#msw-modern-root .msw-modern-statistics-details {min-width:0;max-width:100%;container-type:inline-size}\n#msw-modern-root .msw-modern-debug-details > summary,#msw-modern-root .msw-modern-statistics-details > summary {cursor:pointer;font-weight:650;color:var(--msw-accent);padding:5px 0}\n#msw-modern-root .msw-debug-mode {display:inline-block;vertical-align:middle;margin-left:6px;border:1px solid var(--msw-border);border-radius:12px;padding:2px 8px;background:var(--msw-soft);color:var(--msw-accent);font-size:12px;font-weight:600;white-space:nowrap}\n#msw-modern-root .msw-debug-note {margin:5px 0 10px;color:var(--msw-muted);font-size:13px;overflow-wrap:anywhere;line-height:1.45}\n#msw-modern-root .msw-debug-toolbar {display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap;margin:0 0 9px;min-width:0}\n#msw-modern-root .msw-debug-actions,#msw-modern-root .msw-debug-options {display:flex;align-items:center;gap:6px;flex-wrap:wrap;min-width:0}\n#msw-modern-root .msw-scan-toggle {display:inline-flex;align-items:center;gap:6px;min-height:40px;cursor:pointer}\n#msw-modern-root .msw-scan-toggle[hidden],#msw-modern-root:not([data-msw-diag-view]) .msw-scan-toggle {display:none!important}\n#msw-modern-root .msw-scan-toggle input {width:18px;height:18px}\n#msw-modern-root .msw-diag-pair {display:flex;align-items:center;gap:4px;min-width:0}\n/* Hide until the diagnosis tab is selected, including before UI initialisation. */\n#msw-modern-root:not([data-msw-diag-view]) .msw-modern-debug-panel :is(.msw-diag-pair,[data-msw-diag8-download],[data-msw-diag8-fix],[data-msw-diag8-status],[data-msw-diag8-stop]) {display:none!important}\n#msw-modern-root .msw-diag-pair [data-msw-diag8-start] {min-width:0;flex:1}\n#msw-modern-root .msw-diag-pair input[name=\"info\"] {width:34px;flex:none;padding:0}\n#msw-modern-root #msw-diag-title {display:flex;align-items:center;gap:10px;overflow-wrap:anywhere;cursor:grab;user-select:none;touch-action:none;padding:12px 0;margin:-10px 0 0;border-bottom:1px solid currentColor}\n#msw-modern-root #msw-diag-title::before {content:\"\\283F\";font-size:20px;opacity:.75}\n#msw-modern-root #msw-diag-title:active {cursor:grabbing}\n#msw-modern-root #msw-diag-title:focus-visible {outline:2px solid currentColor}\n#msw-modern-root [data-msw-diag8-modal]::backdrop {touch-action:none}\n#msw-modern-root [data-msw-diag8-modal] code {display:block;overflow-wrap:anywhere;white-space:normal;margin:6px 0}\n#msw-modern-root [data-msw-diag8-modal] [data-batch-abort] {display:block;margin:12px 0 0;background:#9e2924!important;color:white!important}\n#msw-modern-root [data-msw-diag8-modal] [data-batch-abort][hidden] {display:none!important}\n#msw-modern-root [data-msw-diag8-modal] button {min-height:40px;padding:8px 14px;border:1px solid currentColor;border-radius:6px;cursor:pointer}\n#msw-modern-root [data-msw-diag8-start] {color:var(--msw-accent);font-weight:600;border-color:currentColor}\n#msw-modern-root .msw-debug-actions input[type=\"button\"][data-msw-diag8-fix] {background:#146438!important;color:white!important;border:2px solid #094626!important;font-weight:700!important;border-radius:6px;cursor:pointer}\n#msw-modern-root [data-msw-diag8-fix]:is(:focus-visible,:hover):enabled {outline:3px solid #146438;outline-offset:2px}\n#msw-modern-root [data-msw-diag8-fix]:disabled {opacity:.68;cursor:wait}\n#msw-modern-root [data-msw-diag8-fix][hidden] {display:none!important}\n#msw-modern-root [data-msw-diag8-download]:disabled {opacity:.55;cursor:not-allowed}\n#msw-modern-root [data-msw-diag8-download][hidden] {display:none!important}\ndialog.msw-report-reader {box-sizing:border-box;width:min(94vw,900px);max-width:96vw;max-height:92vh;padding:14px;border:1px solid #888;border-radius:10px;background:Canvas;color:CanvasText;overflow:auto}\ndialog.msw-report-reader[open] {display:flex;flex-wrap:wrap;align-items:center;gap:10px}\n#msw-modern-root .msw-find-red.msw-find-red {outline:2px solid #c12429!important;outline-offset:1px;box-shadow:inset 4px 0 #c12429!important;scroll-margin-block:90px}\n#msw-modern-root .msw-finding-links,dialog.msw-report-reader .msw-finding-links {display:grid;gap:6px;max-height:24vh;overflow:auto;flex:0 0 100%;min-width:0;margin:6px 0}\n.msw-finding-links:empty {display:none!important}\n#msw-modern-root .msw-finding-links button,dialog.msw-report-reader .msw-finding-links button {box-sizing:border-box;display:block;width:100%;height:auto!important;min-height:44px;text-align:left;white-space:normal!important;overflow-wrap:anywhere;border:1px solid #cd8d88;border-left:4px solid #b32024;border-radius:6px;background:#fff0eb!important;color:#831b1b!important;padding:9px 12px;cursor:pointer;font:inherit;line-height:1.45}\ndialog.msw-report-reader::backdrop {background:rgba(0,0,0,.52)}\ndialog.msw-report-reader strong {flex:1;min-width:0;overflow-wrap:anywhere}\ndialog.msw-report-reader textarea {flex:0 0 100%;width:100%;min-width:0;box-sizing:border-box;height:54vh;height:52dvh;resize:vertical;font:14px/1.45 monospace;white-space:pre-wrap;overflow-wrap:anywhere;background:Canvas;color:CanvasText;padding:10px}\ndialog.msw-report-reader button {min-height:44px;padding:7px 12px;border:1px solid currentColor;border-radius:6px;color:inherit;background:transparent;cursor:pointer}\ndialog.msw-report-reader [role=status] {flex-basis:100%}\ndialog.msw-report-reader [role=status]:empty {display:none}\n/* Autokorrektur: dieselbe responsive Vorschau in allen Device-Ansichten. */\n#msw-modern-root .msw-repair-dialog {box-sizing:border-box;width:min(880px,calc(100vw - 24px));max-width:calc(100vw - 24px);max-height:calc(100vh - 24px);max-height:calc(100dvh - 24px);margin:auto;padding:0;border:1px solid var(--msw-border,currentColor);border-radius:12px;background:var(--msw-card,Canvas);color:var(--msw-ink,CanvasText);box-shadow:0 12px 45px #0005;font:inherit;overflow:hidden}\n#msw-modern-root .msw-repair-dialog:not([open]) {display:none!important}\n#msw-modern-root .msw-repair-dialog[open] {display:flex;flex-direction:column}\n#msw-modern-root .msw-missing {\n display:flex;flex-flow:row wrap;align-items:center;justify-content:space-between;\n gap:6px 12px;box-sizing:border-box;width:100%;margin:7px 0 2px;padding:6px 9px;\n border-left:3px solid #bc7718;border-radius:4px 8px 8px 4px;background:rgba(207,145,35,.11);\n font-weight:400;font-size:14px;line-height:1.35;color:var(--msw-ink,inherit);white-space:normal;\n}\n#msw-modern-root .msw-missing strong{display:inline-flex;align-items:center;gap:7px;font-size:14px;font-weight:600;overflow-wrap:anywhere}\n#msw-modern-root .msw-missing strong::before{content:'!';display:inline-grid;place-items:center;flex:none;width:17px;height:17px;border-radius:50%;background:#a4630c;color:white;font:700 13px/1 sans-serif}\n#msw-modern-root .msw-missing :is(button,input[type=button]){box-sizing:border-box;margin:0;padding:6px 11px;min-height:36px;width:auto;max-width:100%;font-weight:400;font-size:14px;line-height:1.3;color:var(--msw-accent,inherit);background:var(--msw-card,transparent);border:1px solid var(--msw-border,currentColor);border-radius:6px;cursor:pointer;white-space:normal}\n#msw-modern-root .msw-missing button:disabled{opacity:.65;cursor:wait}\n#msw-modern-root .msw-missing [role=status]:empty{display:none}\n#msw-modern-root .msw-missing [role=status]{flex-basis:100%;font-size:13px;font-weight:400}\n#msw-modern-root .msw-missing input[type=text]{min-width:100px;max-width:100%;flex:1 1 130px;box-sizing:border-box;margin:0;padding:6px;font-size:16px}\n#msw-modern-root #msw-known[hidden]{display:none!important}\n#msw-modern-root #msw-known{color:#8e1818;background:#ffeded;border-color:#bb4242;gap:6px;padding:6px 10px}\n#msw-modern-root #msw-header-issues[hidden]{display:none!important}\n#msw-modern-root #msw-header-issues{background:#fff2cf;color:#75420b;border-color:#c69142}\n#msw-modern-root #msw-header-issues .msw-header-config-text>*{color:inherit}\n#content .msw-event-jump,#msw-modern-root .msw-event-jump{outline:3px solid #bc720b!important;outline-offset:3px;scroll-margin-block:20px;border-radius:5px}\n#msw-modern-root .msw-missing.msw-issue-focus{outline:3px solid #bc720b;outline-offset:2px;scroll-margin-block:16px}\n#msw-modern-root .msw-missing-trigger strong{flex-basis:100%}\n@media(max-width:720px){\n #msw-modern-root .msw-missing :is(button,input){min-height:44px}\n #msw-modern-root .msw-missing{padding:5px 7px;gap:5px 8px}\n #msw-modern-root .msw-missing:not(.msw-missing-trigger){\n  display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,136px),1fr));\n  margin:12px 0 16px;padding:12px;gap:12px;align-items:center;\n }\n #msw-modern-root .msw-missing button[data-msw-target-check]{width:100%;min-height:44px}\n #msw-modern-root .msw-missing [role=status]{grid-column:1/-1}\n}\n@container(max-width:285px){#msw-modern-root .msw-missing button{flex:1 0 100%}}\n#msw-modern-root .msw-repair-dialog::backdrop {background:#0007}\n#msw-modern-root .msw-repair-head {padding:16px 18px 12px;border-bottom:1px solid var(--msw-border);display:flex;flex-direction:column;gap:6px;min-width:0}\n#msw-modern-root .msw-repair-head h3 {font-size:20px;line-height:1.25;margin:0;color:var(--msw-accent);overflow-wrap:anywhere}\n#msw-modern-root .msw-repair-safe {align-self:flex-start;border:1px solid #278246;border-radius:5px;padding:3px 8px;font-size:12px;font-weight:650;color:var(--msw-ink);background:color-mix(in srgb,#278246 13%,var(--msw-card))}\n#msw-modern-root .msw-repair-device {font-weight:650;overflow-wrap:anywhere}\n#msw-modern-root .msw-repair-meta {display:flex;flex-wrap:wrap;gap:5px;font-size:12px;min-width:0}\n#msw-modern-root .msw-repair-meta span {border:1px solid var(--msw-border);border-radius:5px;padding:3px 7px;overflow-wrap:anywhere;max-width:100%}\n#msw-modern-root .msw-repair-body {min-height:0;overflow:auto;overscroll-behavior:contain;padding:14px 18px;display:flex;flex-direction:column;gap:10px}\n#msw-modern-root .msw-repair-body p {margin:0;overflow-wrap:anywhere}\n#msw-modern-root .msw-repair-diff {display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:10px;align-items:stretch}\n#msw-modern-root .msw-repair-value {border:1px solid var(--msw-border);border-left:3px solid var(--msw-border);border-radius:7px;min-width:0;padding:10px}\n#msw-modern-root .msw-repair-before {border-left-color:#b54747;background:color-mix(in srgb,#b54747 7%,var(--msw-card))}\n#msw-modern-root .msw-repair-after {border-left-color:#278246;background:color-mix(in srgb,#278246 8%,var(--msw-card))}\n#msw-modern-root .msw-repair-value strong {display:block;margin-bottom:8px;font-size:14px}\n#msw-modern-root .msw-repair-value pre {margin:0;min-width:0;max-width:100%;font:13px/1.5 ui-monospace,SFMono-Regular,Consolas,monospace;white-space:pre-wrap;overflow-wrap:anywhere;word-break:normal;color:inherit;background:transparent;border:0;padding:0}\n#msw-modern-root .msw-repair-value mark {font:inherit;font-weight:700;color:#fff;border-radius:2px;padding:0 1px}\n#msw-modern-root .msw-repair-before mark {background:#a82d32}\n#msw-modern-root .msw-repair-after mark {background:#146438}\n#msw-modern-root .msw-repair-note {font-size:13px;color:var(--msw-muted)}\n#msw-modern-root .msw-repair-footer {display:flex;justify-content:flex-end;align-items:stretch;flex-wrap:wrap;gap:8px;padding:12px 18px;border-top:1px solid var(--msw-border)}\n#msw-modern-root .msw-repair-footer button {box-sizing:border-box;font:inherit;min-height:44px;max-width:100%;padding:8px 14px;border:1px solid var(--msw-border);border-radius:5px;background:var(--msw-card);color:var(--msw-ink);cursor:pointer;white-space:normal}\n#msw-modern-root .msw-repair-footer button:focus-visible {outline:2px solid var(--msw-accent);outline-offset:2px}\n#msw-modern-root .msw-repair-footer .msw-repair-apply {background:#146438;color:#fff;border-color:#094626;font-weight:600}\n@media (max-width:640px) {\n #msw-modern-root .msw-repair-diff {grid-template-columns:minmax(0,1fr)}\n #msw-modern-root .msw-repair-head,#msw-modern-root .msw-repair-body,#msw-modern-root .msw-repair-footer {padding:12px}\n #msw-modern-root .msw-repair-footer button {flex:1 1 auto;padding:7px 10px}\n #msw-modern-root .msw-repair-head h3 {font-size:18px}\n}\n#msw-modern-root [data-msw-diag8-status]:not(:empty) {padding:6px 0 10px;font-size:.95em;overflow-wrap:anywhere}\n#msw-modern-root .msw-debug-actions button.msw-live-tree {display:inline-flex;align-items:center;justify-content:center;gap:5px;font-weight:400;vertical-align:middle}\n#msw-modern-root .msw-debug-actions button.msw-live-tree svg {color:var(--msw-accent);flex:0 0 14px!important;width:14px!important;height:14px!important;min-width:14px!important;min-height:14px!important;max-width:14px!important;max-height:14px!important;margin:0!important;padding:0!important}\n#msw-modern-root .msw-modern-debug-panel .msw-debug-actions :is(input[type=\"button\"]:not(.msw-context-help),button.msw-live-tree) {box-sizing:border-box!important;height:34px!important;min-height:34px!important;max-height:34px!important;margin:0!important}\n#msw-modern-root .msw-modern-debug-panel .msw-diag-actions {border-top:1px solid var(--msw-border);padding-top:10px;margin-bottom:8px}\n#msw-modern-root .msw-modern-debug-panel .msw-diag-actions:empty,#msw-modern-root:not([data-msw-diag-view]) .msw-diag-actions {display:none!important}\n#msw-modern-root [data-msw-diag8-status][data-complete]:not(:empty) {color:var(--msw-accent)}\n#msw-modern-root [data-msw-diag8-status][data-complete]:not(:empty)::before {content:\"\u2713 \"}\n@media(max-width:720px){\n #msw-modern-root .msw-modern-debug-panel .msw-debug-actions :is(input[type=\"button\"]:not(.msw-context-help),button.msw-live-tree) {height:44px!important;min-height:44px!important;max-height:none!important}\n}\n#msw-modern-root .msw-debug-actions button.msw-live-tree:disabled {opacity:.55;cursor:not-allowed}\n.msw-restriction-icon{display:inline-block;position:relative;margin-inline-start:.35em;color:inherit;font-size:.95em;font-weight:600;line-height:1;vertical-align:middle;white-space:nowrap;cursor:help;flex:none}\n.msw-restriction-icon:not(.msw-restriction-dynamic)[tabindex]:focus::after{content:attr(title);position:absolute;z-index:100;inset-inline-end:0;top:calc(100% + 4px);padding:5px 8px;border-radius:4px;background:#33433a;color:#fff;font:12px/1.3 system-ui,sans-serif;white-space:nowrap;box-shadow:0 2px 6px #0002;pointer-events:none}\n.msw-restriction-icon:focus-visible{outline:2px solid currentColor;outline-offset:3px;border-radius:50%}\n#msw-modern-root .msw-debug-actions button.msw-live-tree[aria-expanded=\"true\"] {background:var(--msw-soft);background:color-mix(in srgb,var(--msw-card) 84%,var(--msw-accent));border-color:var(--msw-accent)}\n#msw-modern-root .msw-live-tree:focus-visible {outline:2px solid var(--msw-accent);outline-offset:2px}\n#msw-modern-root .msw-debug-actions :is(input[type=\"button\"],button.msw-live-tree) {min-height:34px;padding:6px 10px;max-width:100%;white-space:normal}\n#msw-modern-root .msw-debug-toggle {display:flex;align-items:center;gap:7px;min-height:34px;padding:5px 9px;border:1px solid var(--msw-border);border-radius:6px;background:var(--msw-bg);color:var(--msw-ink);font-size:13px;cursor:pointer;min-width:0}\n#msw-modern-root .msw-debug-toggle input[type=\"checkbox\"] {accent-color:var(--msw-accent);width:17px;height:17px;flex:0 0 auto;margin:0}\n#msw-modern-root .msw-debug-toggle:has(input:checked) {background:var(--msw-soft)}\n#msw-modern-root .msw-modern-debug-details textarea[id=\"log\"] {\n display:block;width:100%!important;max-width:100%!important;min-width:0;min-height:180px;height:clamp(210px,38vh,400px);\n resize:vertical;padding:10px 12px;border:1px solid var(--msw-border);border-radius:6px;background:var(--msw-bg);color:var(--msw-ink);\n font-family:ui-monospace,SFMono-Regular,Consolas,\"Liberation Mono\",monospace!important;font-size:13px!important;line-height:1.5;white-space:pre-wrap;overflow-wrap:anywhere;tab-size:4;\n}\n#msw-modern-root .msw-modern-debug-details :is(input,textarea):focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}\n@container (max-width:600px) {\n #msw-modern-root .msw-debug-actions,#msw-modern-root .msw-debug-options {display:grid;grid-template-columns:repeat(2,minmax(0,1fr));width:100%}\n #msw-modern-root .msw-debug-actions :is(input[type=\"button\"],button.msw-live-tree),#msw-modern-root .msw-debug-toggle {width:100%;min-height:44px;font-size:14px}\n #msw-modern-root .msw-debug-toggle {padding:5px 6px;overflow-wrap:anywhere}\n #msw-modern-root .msw-debug-toggle input[type=\"checkbox\"] {width:22px;height:22px}\n #msw-modern-root .msw-modern-debug-details > summary,#msw-modern-root .msw-modern-statistics-details > summary {min-height:44px;padding:12px 0}\n #msw-modern-root .msw-modern-debug-details textarea[id=\"log\"] {min-height:200px;height:clamp(210px,38vh,300px);font-size:14px!important;padding:8px}\n #msw-modern-root .msw-modern-debug-details textarea[id=\"log\"]:focus {font-size:16px!important}\n}\n@media(max-width:720px) {\n #msw-modern-root .msw-debug-actions,#msw-modern-root .msw-debug-options {display:grid;grid-template-columns:repeat(2,minmax(0,1fr));width:100%}\n #msw-modern-root .msw-debug-actions :is(input[type=\"button\"],button.msw-live-tree),#msw-modern-root .msw-debug-toggle {width:100%;min-height:44px;font-size:14px}\n #msw-modern-root .msw-debug-toggle {padding:5px 6px;overflow-wrap:anywhere}\n #msw-modern-root .msw-debug-toggle input[type=\"checkbox\"] {width:22px;height:22px}\n #msw-modern-root .msw-modern-debug-details > summary,#msw-modern-root .msw-modern-statistics-details > summary {min-height:44px;padding:12px 0}\n #msw-modern-root .msw-modern-debug-details textarea[id=\"log\"] {min-height:200px;height:clamp(210px,38vh,300px);font-size:14px!important;padding:8px}\n #msw-modern-root .msw-modern-debug-details textarea[id=\"log\"]:focus {font-size:16px!important}\n}\n/* Handy-Hochformat: Logaktionen normaler Devices umbrechen statt stauchen. */\n@media (max-width:720px) and (orientation:portrait) {\n #msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]) .msw-modern-debug-panel .msw-debug-actions {display:flex;flex-wrap:wrap;align-items:center;width:100%;gap:6px;min-width:0}\n #msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]) .msw-modern-debug-panel .msw-debug-actions > :is(input[type=\"button\"],button.msw-live-tree) {flex:1 1 auto;width:auto!important;max-width:100%;min-height:44px;white-space:nowrap}\n #msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]) .msw-modern-debug-panel .msw-diag-pair {flex:1 0 100%;width:100%;max-width:100%;display:flex;flex-wrap:wrap;gap:6px;align-items:center}\n /* Testdauer als kompaktes, editierbares Feld im Stil der Diagnosebuttons. */\n #msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]) .msw-modern-debug-panel .msw-diag-pair > label {display:inline-grid;flex:0 0 auto;grid-template-columns:minmax(0,1fr) auto;grid-template-rows:auto 1fr;align-items:center;gap:1px 3px;width:6.3em;min-height:44px;padding:3px 8px;border:1px solid var(--msw-border);border-radius:5px;background:var(--msw-card);color:var(--msw-ink);font-size:14px;line-height:1.15;white-space:nowrap;cursor:text}\n #msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]) .msw-modern-debug-panel .msw-diag-pair > label::before {content:attr(data-caption);grid-column:1/-1;grid-row:1;text-align:center;font-size:10px;color:var(--msw-muted)}\n #msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]) .msw-modern-debug-panel .msw-diag-pair [data-msw-duration] {grid-column:1;grid-row:2;box-sizing:border-box;width:100%!important;max-width:100%;min-width:0;min-height:0!important;height:22px;padding:0!important;font:inherit;font-size:16px;text-align:right;color:inherit!important;background:transparent!important;border:0!important;box-shadow:none!important;appearance:textfield;-moz-appearance:textfield}\n #msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]) .msw-modern-debug-panel .msw-diag-pair [data-msw-duration]::-webkit-inner-spin-button,#msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]) .msw-modern-debug-panel .msw-diag-pair [data-msw-duration]::-webkit-outer-spin-button {appearance:none;-webkit-appearance:none;margin:0}\n #msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]) .msw-modern-debug-panel .msw-diag-pair > label:focus-within {outline:2px solid var(--msw-accent);outline-offset:1px}\n #msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]) .msw-modern-debug-panel .msw-diag-pair [data-msw-duration]:focus {outline:none!important}\n #msw-modern-root:not([data-msw-device=\"MSwitch_Config\"]) .msw-modern-debug-panel .msw-diag-pair [data-msw-diag8-start] {flex:1 1 auto;width:auto!important;min-width:min(100%,10em);max-width:100%;min-height:44px;white-space:nowrap}\n}\n#msw-modern-root .msw-modern-trigger-form {width:100%;max-width:980px;table-layout:fixed;margin:8px 0 0;border-spacing:0}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-helpcol {width:32px}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-labelcol {width:37%}\n#msw-modern-root .msw-modern-trigger-form > tbody > tr > td {padding:5px 8px;vertical-align:middle;white-space:normal;overflow-wrap:anywhere}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-heading td {font-weight:650;font-size:14px;color:var(--msw-ink);padding:10px 8px;background:var(--msw-soft);border-radius:5px}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-divider td {border-top:8px solid var(--msw-card);background-clip:padding-box}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-hint {font-size:12px;font-weight:400;color:var(--msw-muted);margin-left:10px}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-input > br {display:none}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-input input[type=\"text\"],\n#msw-modern-root .msw-modern-trigger-form #trigdevnew {width:100%!important;min-width:0;max-width:100%;height:auto;min-height:32px;background:var(--msw-bg);padding:6px 9px}\n#msw-modern-root .msw-modern-trigger-form #searchstringtrigger {max-width:320px}\n#msw-modern-root .msw-modern-trigger-form input[onclick*=\"bigwindow\"] {cursor:pointer}\n#msw-modern-root .msw-modern-trigger-form input:focus-visible,\n#msw-modern-root .msw-modern-trigger-form select:focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-alert td:empty {display:none}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-alert:has(td:empty),\n#msw-modern-root .msw-modern-trigger-form .msw-trig-optional:not(:has(input)) {display:none}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-save td {padding-top:12px;text-align:right}\n@media(max-width:720px) {\n #msw-modern-root .msw-modern-trigger-form colgroup {display:none}\n #msw-modern-root .msw-modern-trigger-form,#msw-modern-root .msw-modern-trigger-form > tbody {display:block;width:100%}\n #msw-modern-root .msw-modern-trigger-form > tbody > tr {display:block}\n #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field {display:grid;grid-template-columns:auto minmax(0,1fr);align-items:center}\n #msw-modern-root .msw-modern-trigger-form > tbody > tr > td {display:block}\n #msw-modern-root .msw-modern-trigger-form .msw-trig-input {grid-column:1/-1}\n #msw-modern-root .msw-modern-trigger-form .msw-trig-hint {display:block;margin-left:0}\n #msw-modern-root .msw-modern-trigger-form[style*=\"collapse\"],#msw-modern-root .msw-modern-trigger-form tr[style*=\"collapse\"] {display:none}\n}\n#msw-modern-root .msw-modern-event-form,\n#msw-modern-root .msw-modern-triggerdetail-form {display:block;width:100%;max-width:980px;min-width:0;margin:8px 0 0;border-spacing:0}\n#msw-modern-root .msw-modern-event-form > tbody,\n#msw-modern-root .msw-modern-triggerdetail-form > tbody {display:block;width:100%;min-width:0}\n#msw-modern-root .msw-modern-event-form > tbody > tr,\n#msw-modern-root .msw-modern-triggerdetail-form > tbody > tr {display:grid;min-width:0;align-items:center;margin-bottom:6px}\n#msw-modern-root .msw-modern-event-form > tbody > tr > td,\n#msw-modern-root .msw-modern-triggerdetail-form > tbody > tr > td {display:block;min-width:0;max-width:100%;padding:5px 8px;white-space:normal;overflow-wrap:anywhere}\n#msw-modern-root .msw-modern-event-form .msw-evt-check,\n#msw-modern-root .msw-modern-event-form .msw-evt-manual {grid-template-columns:32px  minmax(0,37%) minmax(0,1fr);background:var(--msw-bg);border-radius:6px;min-height:42px}\n#msw-modern-root .msw-modern-event-form .msw-evt-unused {display:none}\n#msw-modern-root .msw-modern-event-form .msw-evt-label label {display:block;cursor:pointer}\n#msw-modern-root .msw-modern-event-form .msw-evt-control {display:flex;align-items:center;gap:6px;flex-wrap:wrap}\n#msw-modern-root .msw-modern-event-form .msw-evt-check input[type=\"checkbox\"] {width:20px;height:20px;accent-color:var(--msw-accent);margin:0;cursor:pointer}\n#msw-modern-root .msw-modern-event-form #add_event {flex:1 1 180px;width:100%;min-width:0;min-height:32px;background:var(--msw-card);padding:6px 9px}\n#msw-modern-root .msw-modern-event-form #aw_addevent {flex:0 1 auto}\n /* Eventliste loeschen / Event einfuegen: beide neutrale Aktionen verwenden\n    dieselbe zentrale Schriftfarbe und Button-Typografie. */\n#msw-modern-root .msw-modern-event-form :is(#aw_addevent,#aw_md20) {\n color:var(--msw-ink)!important;font-size:12px!important;font-weight:400!important;line-height:1.3;min-height:32px;\n}\n/* Dynamische Legacy-Inhalte in log/log1/log2/log3\n   unveraendert lassen und ausschliesslich die Darstellung zusammenfassen. */\n#msw-modern-root .msw-modern-event-form .msw-evt-log {\n grid-template-columns:minmax(0,1fr);align-items:start;gap:6px;\n background:var(--msw-bg);border:1px solid var(--msw-border);border-radius:8px;\n padding:12px;margin:10px 0;min-width:0;\n}\n#msw-modern-root .msw-modern-event-form .msw-evt-log:not(:has(> td:not(:empty))) {display:none}\n#msw-modern-root .msw-modern-event-form .msw-evt-log > td:empty {display:none}\n#msw-modern-root .msw-modern-event-form .msw-evt-log > td {\n grid-column:1/-1;width:100%;min-width:0;max-width:100%;padding:0;\n overflow:auto;text-align:left;overflow-wrap:anywhere;font-weight:600;\n color:var(--msw-ink);\n}\n#msw-modern-root .msw-modern-event-form .msw-evt-log > td:has(textarea,select[size],select[multiple],pre) {font-weight:400}\n#msw-modern-root .msw-modern-event-form :is(.msw-event-pause,.msw-event-clear) {\n appearance:none;display:inline-flex;align-items:center;vertical-align:middle;min-height:26px;\n margin:0 0 0 9px;padding:3px 8px;max-width:100%;border:1px solid #599463;border-radius:5px;\n background:color-mix(in srgb,var(--msw-card) 87%,#599463);color:var(--msw-ink);\n font:600 11px/1.3 system-ui,sans-serif;cursor:pointer;white-space:normal;\n}\n#msw-modern-root .msw-modern-event-form .msw-event-clear {border-color:var(--msw-border);background:var(--msw-card)}\n#msw-modern-root .msw-modern-event-form .msw-event-pause[aria-pressed=\"true\"] {\n border-color:#c48c29;background:color-mix(in srgb,var(--msw-card) 72%,#c48c29);\n}\n#msw-modern-root .msw-modern-event-form :is(.msw-event-pause,.msw-event-clear):focus-visible {outline:2px solid var(--msw-accent);outline-offset:2px}\n@media (max-width:720px),(pointer:coarse) {\n #msw-modern-root .msw-modern-event-form :is(.msw-event-pause,.msw-event-clear) {min-height:36px;margin-block:3px}\n}\n#msw-modern-root .msw-modern-event-form .msw-evt-log :is(center,div,span):has(textarea,select[size],select[multiple]) {\n max-width:100%;min-width:0;text-align:left;\n}\n#msw-modern-root .msw-modern-event-form .msw-evt-log > td > :is(center,div):has(textarea,select[size],select[multiple]) {width:100%!important}\n#msw-modern-root .msw-modern-event-form .msw-evt-log :is(textarea,select[multiple],select[size]:not([size=\"1\"]):not([size=\"0\"]),pre) {\n display:block;width:100%!important;max-width:100%!important;min-width:0!important;\n min-height:clamp(180px,30vh,300px)!important;max-height:70vh;\n margin:0;padding:10px 12px;box-sizing:border-box;overflow:auto;\n border:1px solid var(--msw-border)!important;border-radius:6px;\n color:var(--msw-ink)!important;background:var(--msw-card)!important;\n font:400 13px/1.5 ui-monospace,SFMono-Regular,Consolas,\"Liberation Mono\",monospace!important;\n text-align:left;\n}\n#msw-modern-root .msw-modern-event-form .msw-evt-log textarea {\n white-space:pre-wrap!important;overflow-wrap:anywhere;resize:vertical;\n}\n/* Einheitliche Eventmonitor-Flaeche, ohne zusaetzlichen Kartenrahmen. */\n#msw-modern-root .msw-modern-event-form tr.msw-evt-log {background:transparent!important;border:0;padding:0;box-shadow:none!important}\n#msw-modern-root .msw-modern-event-form #lf,\n#msw-modern-root .msw-modern-event-form #lf option:not(:checked) {background:var(--msw-card)!important;color:var(--msw-ink)!important}\n#msw-modern-root .msw-modern-event-form .msw-evt-log pre {white-space:pre-wrap;overflow-wrap:anywhere}\n#msw-modern-root .msw-modern-event-form .msw-evt-log table {max-width:100%;white-space:normal}\n#msw-modern-root .msw-modern-event-form .msw-evt-log :is(textarea,select):focus-visible {\n outline:2px solid var(--msw-accent);outline-offset:-2px;\n}\n#msw-modern-root .msw-modern-event-form .msw-evt-footer {grid-template-columns:minmax(0,1fr);margin:8px 0 0}\n#msw-modern-root .msw-modern-event-form .msw-evt-footer > td {display:flex;flex-wrap:wrap;justify-content:space-between;align-items:center;gap:8px;padding:4px 0 0;border-top:0}\n#msw-modern-root .msw-modern-event-form .msw-evt-test {display:flex;flex:1 1 auto;min-width:0;align-items:center;gap:6px;flex-wrap:wrap}\n#msw-modern-root .msw-modern-event-form .msw-evt-test:empty {display:none}\n#msw-modern-root .msw-modern-event-form #eventtest {flex:1 1 180px;min-width:0;max-width:100%;min-height:32px}\n#msw-modern-root .msw-modern-event-form .msw-evt-save-actions {display:inline-flex;align-items:center;gap:8px;white-space:nowrap}\n#msw-modern-root .msw-modern-event-form #aw_md20 {border-color:var(--msw-border);width:auto!important;min-width:0;flex:0 0 auto}\n#msw-modern-root .msw-modern-event-form .msw-evt-footer:has(.msw-evt-test:empty) {display:none}\n#msw-modern-root .msw-modern-event-form .msw-evt-save-actions #eventsave {flex:none}\n/* Event-Zeile ohne nachtraegliche Statuszeile: Label und Bedienelemente vertikal mittig. */\n#msw-modern-root .msw-modern-event-form tr.msw-evt-check:has(#eventsave) > td {align-self:center}\n#msw-modern-root .msw-modern-event-form tr.msw-evt-check:has(#eventsave) > td.msw-evt-control {justify-content:flex-end;align-items:center;flex-wrap:nowrap}\n#msw-modern-root .msw-modern-event-form .msw-evt-save-actions {vertical-align:middle;flex-wrap:nowrap}\n.msw-feedback-stack {position:fixed;right:16px;bottom:16px;z-index:10001;display:flex;flex-direction:column;align-items:flex-end;gap:8px;max-width:calc(100vw - 32px);pointer-events:none}\n.msw-feedback-toast {box-sizing:border-box;max-width:min(360px,100%);padding:10px 14px;border:1px solid #b8b8b8;border-left:4px solid #777;border-radius:7px;box-shadow:0 3px 14px #0003;background:var(--msw-feedback-bg,#fff);color:var(--msw-feedback-ink,#333);font:inherit;font-size:13px;line-height:1.4;overflow-wrap:anywhere;white-space:normal}\n.msw-feedback-toast[hidden] {display:none!important}\n.msw-feedback-toast[data-tone=\"success\"] {border-left-color:#26834a}\n.msw-feedback-toast[data-tone=\"error\"] {border-left-color:#c43d3d}\n.msw-feedback-toast[data-tone=\"warning\"] {border-left-color:#b98525}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:32px minmax(0,37%) minmax(0,1fr);grid-template-areas:\"help action control\" \"help source control\";gap:0;align-items:center;background:var(--msw-bg);border-radius:6px;border:1px solid var(--msw-border);padding:3px 0}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-help {grid-area:help}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-action {grid-area:action;font-weight:600;padding-bottom:0}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-source {grid-area:source;font-size:12px;color:var(--msw-muted);padding-top:0}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-control {grid-area:control;display:flex;flex-direction:column;gap:5px}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-control select,\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-control input[readonly] {width:100%;min-width:0;max-width:100%;min-height:32px;background:var(--msw-card)!important;padding:6px 9px;border:1px solid var(--msw-border);border-radius:5px;color:var(--msw-ink)}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-control input[readonly] {font-size:12px;color:var(--msw-muted)}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-optional:not(:has(select)) {display:none}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-footer {grid-template-columns:minmax(0,1fr);margin:8px 0 0}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-footer td {padding:8px 0 0;text-align:right;border-top:1px solid var(--msw-border)}\n#msw-modern-root .msw-modern-event-form input:focus-visible,\n#msw-modern-root .msw-modern-event-form select:focus-visible,\n#msw-modern-root .msw-modern-triggerdetail-form input:focus-visible,\n#msw-modern-root .msw-modern-triggerdetail-form select:focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}\n@media(max-width:720px) {\n #msw-modern-root .msw-modern-distributor-details,\n #msw-modern-root .msw-modern-trigger-details {min-width:0;max-width:100%}\n #msw-modern-root .msw-modern-distributor-details > summary,\n #msw-modern-root .msw-modern-trigger-details > summary {min-height:44px;padding:12px 0;line-height:20px}\n #msw-modern-root .msw-modern-trigger-details input[type=\"text\"],\n #msw-modern-root .msw-modern-trigger-details input:not([type]),\n #msw-modern-root .msw-modern-trigger-details select {min-height:44px;font-size:16px;max-width:100%;min-width:0}\n #msw-modern-root .msw-modern-trigger-details input[type=\"button\"] {min-height:44px;max-width:100%;font-size:14px}\n #msw-modern-root .msw-modern-trigger-details input.msw-context-help {min-width:40px;padding:4px}\n #msw-modern-root .msw-modern-trigger-form .msw-trig-input input[type=\"text\"],\n #msw-modern-root .msw-modern-trigger-form #trigdevnew,\n #msw-modern-root .msw-modern-event-form #add_event,\n #msw-modern-root .msw-modern-event-form #eventtest {min-height:44px;font-size:16px}\n #msw-modern-root .msw-modern-event-form :is(#aw_addevent,#aw_md20) {min-height:44px;font-size:14px!important}\n #msw-modern-root .msw-modern-trigger-form #searchstringtrigger {max-width:100%}\n #msw-modern-root .msw-modern-trigger-form #aw_trig {width:100%}\n #msw-modern-root .msw-modern-event-form .msw-evt-check {grid-template-columns:auto minmax(0,1fr) 44px}\n #msw-modern-root .msw-modern-event-form .msw-evt-check .msw-evt-label label {min-height:44px;display:flex;align-items:center}\n #msw-modern-root .msw-modern-event-form .msw-evt-check input[type=\"checkbox\"] {width:24px;height:24px}\n #msw-modern-root .msw-modern-event-form .msw-evt-manual {grid-template-columns:auto minmax(0,1fr)}\n #msw-modern-root .msw-modern-event-form .msw-evt-manual .msw-evt-control {grid-column:1/-1;flex-direction:column;align-items:stretch}\n #msw-modern-root .msw-modern-event-form #add_event,\n #msw-modern-root .msw-modern-event-form #aw_addevent {flex:0 0 auto;width:100%}\n #msw-modern-root .msw-modern-event-form .msw-evt-log {padding:8px}\n #msw-modern-root .msw-modern-event-form .msw-evt-log :is(textarea,select[multiple],select[size]:not([size=\"1\"]):not([size=\"0\"]),pre) {\n  min-height:clamp(160px,35vh,260px)!important;padding:8px;\n  font-size:14px!important;\n }\n #msw-modern-root .msw-modern-event-form .msw-evt-log textarea:focus {font-size:16px!important}\n #msw-modern-root .msw-modern-event-form .msw-evt-footer > td,\n #msw-modern-root .msw-modern-event-form .msw-evt-test {flex-direction:column;align-items:stretch}\n #msw-modern-root .msw-modern-event-form .msw-evt-test,\n #msw-modern-root .msw-modern-event-form #eventtest,\n #msw-modern-root .msw-modern-event-form .msw-evt-save-actions {flex:0 0 auto;max-width:100%}\n #msw-modern-root .msw-modern-event-form #aw_md2 {width:100%}\n #msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:auto minmax(0,1fr);grid-template-areas:\"help action\" \"help source\" \"control control\";padding:6px 0}\n #msw-modern-root .msw-modern-triggerdetail-form .msw-td-control select {min-height:44px;font-size:16px}\n #msw-modern-root .msw-modern-triggerdetail-form #aw_md {width:100%}\n}\n/* Geraeteauswahl (auch als Fallback fuer die Originalvorlage) */\n#msw-modern-root .msw-modern-device-details #affected_second_devices {width:min(440px,100%)!important;min-width:170px}\n#msw-modern-root .msw-modern-device-details #affected_third_devices {min-width:170px}\n#msw-modern-root .msw-modern-device-details {container-type:inline-size;min-width:0}\n#msw-modern-root .msw-modern-device-form,\n#msw-modern-root .msw-modern-device-form > tbody {display:block;width:100%;min-width:0}\n#msw-modern-root .msw-modern-device-form {max-width:1100px;margin:6px 0 0;border-spacing:0}\n#msw-modern-root .msw-modern-device-form[style*=\"collapse\"] {display:none!important}\n#msw-modern-root .msw-modern-device-form > tbody {display:grid;gap:10px}\n#msw-modern-root .msw-modern-device-form > tbody > tr > td {padding:0;min-width:0;white-space:normal}\n#msw-modern-root .msw-modern-device-form .msw-dev-status {display:block}\n#msw-modern-root .msw-modern-device-form .msw-dev-status:not(:has(input)) {display:none}\n#msw-modern-root .msw-modern-device-form .msw-dev-status td {display:flex;align-items:center;flex-wrap:wrap;gap:6px;padding:8px;background:var(--msw-bg);border-radius:6px}\n#msw-modern-root .msw-modern-device-form .msw-dev-tools {display:grid;grid-template-columns:minmax(0,1fr) minmax(140px,30%);gap:10px;align-items:end}\n#msw-modern-root .msw-modern-device-form .msw-dev-tools td {display:flex;flex-direction:column;gap:4px}\n#msw-modern-root .msw-modern-device-form .msw-dev-tools label {font-size:12px;font-weight:600;color:var(--msw-muted)}\n#msw-modern-root .msw-modern-device-form #searchstring,\n#msw-modern-root .msw-modern-device-form #modtype {width:100%!important;min-width:0;max-width:100%;min-height:36px;background:var(--msw-bg);padding:7px 10px}\n/* Single table cell prevents mobile FHEMWEB column hiding from affecting either list. */\n#msw-modern-root .msw-modern-device-form .msw-dev-lists-row,\n#msw-modern-root .msw-modern-device-form .msw-dev-lists-row > td {display:block!important;width:100%;min-width:0;box-sizing:border-box}\n#msw-modern-root .msw-modern-device-form .msw-dev-lists {display:grid;grid-template-columns:minmax(0,1fr) auto minmax(0,1fr);gap:10px;align-items:stretch}\n#msw-modern-root .msw-modern-device-form .msw-dev-list {display:flex!important;visibility:visible;min-width:0;box-sizing:border-box;flex-direction:column;gap:8px;border:1px solid var(--msw-border);border-radius:7px;background:var(--msw-bg);padding:10px}\n#msw-modern-root .msw-modern-device-form .msw-dev-list > label {font-weight:650;font-size:14px;overflow-wrap:anywhere}\n#msw-modern-root .msw-modern-device-form :is(#affected_second_devices,#affected_third_devices) {\n width:100%!important;min-width:0!important;max-width:100%;height:clamp(180px,25vh,260px)!important;\n background:var(--msw-card);color:var(--msw-ink);padding:5px;border:1px solid var(--msw-border);border-radius:5px;font-size:13px;\n}\n#msw-modern-root .msw-modern-device-form :is(#affected_second_devices,#affected_third_devices) option {padding:5px 6px;line-height:1.35}\n#msw-modern-root .msw-modern-device-form .msw-dev-transfer {display:flex;flex-direction:column;justify-content:center;gap:8px;min-width:0}\n#msw-modern-root .msw-modern-device-form .msw-dev-transfer-action {display:flex;align-items:center;gap:4px;min-height:40px;padding:4px 8px;border:1px solid var(--msw-border);border-radius:6px;background:var(--msw-card);color:var(--msw-accent);cursor:pointer;font-size:12px;font-weight:600;white-space:normal}\n#msw-modern-root .msw-modern-device-form .msw-dev-transfer-action input {padding:4px;border:0;background:transparent;color:inherit;font-weight:650;flex:0 0 auto;min-height:30px}\n#msw-modern-root .msw-modern-device-form .msw-dev-transfer-action:hover {background:var(--msw-soft)}\n#msw-modern-root .msw-modern-device-form .msw-dev-transfer-action:focus-within,\n#msw-modern-root .msw-modern-device-form :is(input,select):focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}\n#msw-modern-root .msw-modern-device-form .msw-dev-footer {display:block;margin-top:2px}\n#msw-modern-root .msw-modern-device-form .msw-dev-footer td {display:flex;justify-content:flex-end;align-items:center;border-top:1px solid var(--msw-border);padding:10px 0 0}\n/* An die Breite des FHEMWEB-Inhalts statt nur an das Browserfenster anpassen. */\n@container (max-width:620px) {\n #msw-modern-root .msw-modern-device-form .msw-dev-tools,\n #msw-modern-root .msw-modern-device-form .msw-dev-lists {grid-template-columns:minmax(0,1fr)}\n #msw-modern-root .msw-modern-device-form .msw-dev-transfer {display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:6px}\n #msw-modern-root .msw-modern-device-form .msw-dev-transfer-action {justify-content:center;min-height:44px;overflow-wrap:anywhere;padding:4px}\n #msw-modern-root .msw-modern-device-form :is(#searchstring,#modtype) {min-height:44px;font-size:16px}\n #msw-modern-root .msw-modern-device-form :is(#affected_second_devices,#affected_third_devices) {height:185px!important;font-size:16px}\n #msw-modern-root .msw-modern-device-form .msw-dev-footer :is(#aw_dev,#aw_new_dev) {width:100%;min-height:44px}\n}\n/* Fallback fuer Browser ohne Container Queries. */\n@media(max-width:720px) {\n #msw-modern-root .msw-modern-device-form .msw-dev-tools,\n #msw-modern-root .msw-modern-device-form .msw-dev-lists {grid-template-columns:minmax(0,1fr)}\n #msw-modern-root .msw-modern-device-form .msw-dev-transfer {display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:6px}\n #msw-modern-root .msw-modern-device-form .msw-dev-transfer-action {justify-content:center;min-height:44px;overflow-wrap:anywhere;padding:4px}\n #msw-modern-root .msw-modern-device-form :is(#searchstring,#modtype) {min-height:44px;font-size:16px}\n #msw-modern-root .msw-modern-device-form :is(#affected_second_devices,#affected_third_devices) {height:185px!important;font-size:16px}\n #msw-modern-root .msw-modern-device-form .msw-dev-footer :is(#aw_dev,#aw_new_dev) {width:100%;min-height:44px}\n}\n#msw-modern-root .msw-modern-route {margin-left:4px;white-space:nowrap}\n#msw-modern-root .msw-modern-diagnostic {display:grid;grid-template-columns:minmax(100px,160px) minmax(0,1fr);gap:8px 12px}\n#msw-modern-root .msw-modern-diagnostic dt {color:var(--msw-muted)}\n#msw-modern-root .msw-modern-diagnostic .msw-learn-file {overflow-wrap:anywhere}\n#msw-modern-root .msw-modern-diagnostic [data-msw-learn][data-state=\"error\"] {color:#b51c30;font-weight:bold}\n#msw-modern-root .msw-modern-diagnostic [data-msw-learn][data-state=\"saved\"] {color:var(--msw-accent,#206837)}\n@media(max-width:600px){#msw-modern-root .msw-modern-diagnostic .msw-learn-file,#msw-modern-root .msw-modern-diagnostic .msw-learn-file+dd {grid-column:1/-1}\n#msw-modern-root .msw-modern-diagnostic .msw-learn-file+dd {margin-top:-5px;margin-bottom:5px}}\n#msw-modern-root .msw-modern-diagnostic dd {margin:0;overflow-wrap:anywhere}\n/* Diagnose: native Statistikausgabe im Kartenlayout, keine globalen Styles. */\n#msw-modern-root .msw-modern-statistics-content {overflow-x:auto;min-width:0}\n#msw-modern-root .msw-modern-statistics-content table {border-collapse:collapse;max-width:100%;font-size:inherit;color:inherit;background:transparent}\n#msw-modern-root .msw-modern-statistics-content td {padding:4px 8px 4px 0;vertical-align:middle;overflow-wrap:anywhere}\n#msw-modern-root .msw-modern-statistics-content tr:hover {background:var(--msw-soft)}\n#msw-modern-root .msw-modern-statistics-content hr {border:0;border-top:1px solid var(--msw-border);margin:7px 0}\n#msw-modern-root .msw-modern-statistics-content select {max-width:min(100%,480px);width:100%;min-width:0}\n#msw-modern-root .msw-modern-statistics-content [role='status'] {color:var(--msw-muted)}\n#msw-modern-root .msw-modern-dirty {color:var(--msw-muted);font-size:12px;font-weight:400;margin-left:10px}\n@media(max-width:720px) {\n #msw-modern-root {padding:9px}\n #msw-modern-root .msw-modern-actions tr[name$=\"-PLAIN\"] > td > table > tbody {grid-template-columns:minmax(0,1fr)}\n #msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table > tbody > tr:first-child > td {flex:1 1 100%}\n}\n/* volle Kopfzeilenbreite und FHEM-Style-Flaechen.\n   Ein Flex-TR in einer nativen, dreispaltigen Tabelle erzeugt eine anonyme\n   Tabellenzelle und kann deshalb auf ein Drittel der Breite schrumpfen.\n   Nur die Darstellung der vorhandenen Zeilen/Zellen aendern, DOM/Namen bleiben gleich. */\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor,\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody {\n display:block;width:100%;max-width:100%;min-width:0;\n}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr {\n display:block;width:100%;max-width:100%;min-width:0;\n}\n/* Das alte Javascript kann beim Aufklappen display:table-row explizit setzen.\n   Nur diesen sichtbaren Zustand umsetzen. Inline display:none niemals uebergehen. */\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:not(:first-child):is([style*=\"display:table-row\" i],[style*=\"display: table-row\" i]) {display:block!important}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr[hidden] {display:none!important}\n/* Alte Speicherzeile bleibt f\u00fcr JavaScript verf\u00fcgbar, belegt aber keinen Platz im Layout. */\n#msw-modern-root .msw-modern-actions > div.msw-modern-card-ready > table.msw-branch-editor > tbody > tr[id$=\"-SAVE-BUTTON\"] {display:none!important}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr > td {\n display:block;width:100%;max-width:100%;min-width:0;\n}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child {\n display:flex;flex-wrap:wrap;align-items:center;width:100%;gap:5px;\n}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:first-child {flex:1 1 100%;width:100%}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(2) {display:flex;flex:0 1 auto;width:auto;max-width:100%}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {\n display:flex;flex:1 1 650px;width:auto;max-width:100%;justify-content:flex-start;flex-wrap:wrap;gap:6px;min-width:0;\n}\n#msw-modern-root .msw-branch-editor .msw-branch-kv {flex:0 0 auto;max-width:100%;white-space:nowrap;overflow-wrap:normal;word-break:normal}\n#msw-modern-root .msw-branch-editor .msw-branch-kv > span {flex:0 0 auto;min-width:0;white-space:nowrap;overflow-wrap:normal;word-break:normal}\n/* Bei schmalem Inhalt zwei gleichmaessige Reihen mit Label oberhalb des Selektors.\n   Dadurch entstehen keine senkrechten, buchstabenweise umgebrochenen Texte. */\n@container (max-width:620px) {\n #msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(2),\n #msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {flex-basis:100%}\n #msw-modern-root .msw-branch-editor .msw-branch-kv {flex:0 0 calc((100% - 6px)/2);max-width:calc((100% - 6px)/2);flex-direction:column;align-items:stretch;justify-content:flex-start;white-space:normal}\n #msw-modern-root .msw-branch-editor .msw-branch-kv > span {white-space:normal;overflow-wrap:normal;word-break:normal}\n #msw-modern-root .msw-branch-editor .msw-branch-kv select {width:100%;max-width:100%}\n}\n@container (max-width:320px) {\n #msw-modern-root .msw-branch-editor .msw-branch-kv {flex-basis:100%;max-width:100%}\n}\n@media (max-width:720px) {\n #msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(2),\n #msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {flex-basis:100%}\n}\n@media (max-width:620px) {\n #msw-modern-root .msw-branch-editor .msw-branch-kv {flex:0 0 calc((100% - 6px)/2);max-width:calc((100% - 6px)/2);flex-direction:column;align-items:stretch;justify-content:flex-start;white-space:normal}\n #msw-modern-root .msw-branch-editor .msw-branch-kv > span {white-space:normal;overflow-wrap:normal;word-break:normal}\n #msw-modern-root .msw-branch-editor .msw-branch-kv select {width:100%;max-width:100%}\n}\n@media (max-width:320px) {\n #msw-modern-root .msw-branch-editor .msw-branch-kv {flex-basis:100%;max-width:100%}\n}\n/* Die FHEM-Tabellenstile (auch direkt auf TR/TD) duerfen nicht als fremde\n   Farbstreifen durch die Karten scheinen. Strukturzellen transparent machen.\n   Eigentliche Karten und Titel erhalten weiterhin dynamische Theme-Variablen. */\n#msw-modern-root table.msw-branch-editor,\n#msw-modern-root table.msw-branch-editor > tbody,\n#msw-modern-root table.msw-branch-editor > tbody > tr,\n#msw-modern-root table.msw-branch-editor > tbody > tr > td,\n#msw-modern-root table.msw-branch-editor .msw-branch-cmd > tbody,\n#msw-modern-root table.msw-branch-editor .msw-branch-cmd > tbody > tr,\n#msw-modern-root table.msw-branch-editor .msw-branch-cmd > tbody > tr > td,\n#msw-modern-root table.msw-branch-editor > tbody > tr > td > table:not(.msw-branch-cmd),\n#msw-modern-root table.msw-branch-editor > tbody > tr > td > table:not(.msw-branch-cmd) > tbody,\n#msw-modern-root table.msw-branch-editor > tbody > tr > td > table:not(.msw-branch-cmd) > tbody > tr,\n#msw-modern-root table.msw-branch-editor > tbody > tr > td > table:not(.msw-branch-cmd) > tbody > tr > td,\n#msw-modern-root table.msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table,\n#msw-modern-root table.msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody,\n#msw-modern-root table.msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr,\n#msw-modern-root table.msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr > td {\n background:transparent!important;box-shadow:none!important;border:0!important;\n}\n#msw-modern-root table.msw-branch-editor .msw-branch-cmd {background:var(--msw-bg)!important;border-color:var(--msw-border)!important;box-shadow:none!important}\n#msw-modern-root table.msw-branch-editor .msw-branch-cmd > tbody > tr > td.msw-branch-cmd-title {background:var(--msw-soft)!important}\n#msw-modern-root table.msw-branch-editor > tbody > tr[name$=\"-PLAIN\"] > td > table > tbody > tr > td {background:var(--msw-bg)!important}\n#msw-modern-root table.msw-branch-editor .msw-branch-kv {background:var(--msw-bg)!important;border-color:var(--msw-border)!important}\n#msw-modern-root table.msw-branch-editor .msw-branch-repeat-fields {background:var(--msw-bg)!important;border-color:var(--msw-border)!important}\n#msw-modern-root table.msw-branch-editor .msw-branch-title-toggle {background:transparent!important;box-shadow:none!important}\n#msw-modern-root table.msw-branch-editor :is(input[type=\"text\"],input[type=\"\"],input:not([type]),textarea) {\n background:var(--msw-card)!important;color:var(--msw-ink);border-color:var(--msw-border);\n}\n#msw-modern-root table.msw-branch-editor select {background-color:var(--msw-card)!important;color:var(--msw-ink);border-color:var(--msw-border)}\n/* Auch die anderen Modern-Formulare von den alten Tabellenflaechen trennen.\n   Gezielte Akzent-/Kartenflaechen unten wiederherstellen, Widget-Inhalte unangetastet. */\n#msw-modern-root :is(table.msw-modern-trigger-form,table.msw-modern-event-form,table.msw-modern-triggerdetail-form,table.msw-modern-device-form),\n#msw-modern-root :is(table.msw-modern-trigger-form,table.msw-modern-event-form,table.msw-modern-triggerdetail-form,table.msw-modern-device-form) > tbody,\n#msw-modern-root :is(table.msw-modern-trigger-form,table.msw-modern-event-form,table.msw-modern-triggerdetail-form,table.msw-modern-device-form) > tbody > tr,\n#msw-modern-root :is(table.msw-modern-trigger-form,table.msw-modern-event-form,table.msw-modern-triggerdetail-form,table.msw-modern-device-form) > tbody > tr > td,\n#msw-modern-root #Distributor > table,\n#msw-modern-root #Distributor > table > tbody,\n#msw-modern-root #Distributor > table > tbody > tr,\n#msw-modern-root #Distributor > table > tbody > tr > td,\n#msw-modern-root .msw-modern-actions > table[data-msw-details] > tbody > tr,\n#msw-modern-root .msw-modern-actions > table[data-msw-details] > tbody > tr > td {\n background:transparent!important;box-shadow:none!important;\n}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-heading > td {background:var(--msw-soft)!important}\n#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual,.msw-evt-log),\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-field,\n#msw-modern-root .msw-modern-device-form .msw-dev-status > td,\n#msw-modern-root .msw-modern-device-form .msw-dev-list {background:var(--msw-bg)!important}\n/* zwei Event-Optionen in einer Zeile.\n   Die Original-TRs, Hilfe-Buttons, Checkboxen und Eventhandler bleiben erhalten.\n   Flex-Wrap richtet sich nach der tatsaechlich verfuegbaren Inhaltsbreite. */\n#msw-modern-root .msw-modern-event-form > tbody {\n display:flex;flex-wrap:wrap;column-gap:8px;\n}\n#msw-modern-root .msw-modern-event-form > tbody > tr {\n flex:0 0 100%;max-width:100%;\n}\n#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {\n flex:1 1 360px;min-width:0;\n grid-template-columns:auto minmax(0,1fr) auto;\n align-items:center;\n}\n#msw-modern-root .msw-modern-event-form .msw-evt-check > .msw-evt-label label {\n overflow-wrap:normal;word-break:normal;\n}\n#msw-modern-root .msw-modern-event-form .msw-evt-check > .msw-evt-control {\n justify-content:flex-end;\n}\n@media (max-width:720px) {\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {\n  flex:0 0 100%;grid-template-columns:auto minmax(0,1fr) 44px;\n }\n #msw-modern-root .msw-modern-event-form .msw-evt-check > .msw-evt-control {\n  justify-content:center;\n }\n}\n#msw-modern-root .msw-modern-native-overview {\n box-sizing:border-box;min-width:0;max-width:100%;margin:0 0 14px;padding:10px 12px;\n background:var(--msw-card);color:var(--msw-ink);border:1px solid var(--msw-border);\n border-radius:8px;overflow-x:auto;\n}\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-block,\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-table,\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-table > tbody,\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-table > tbody > tr,\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-table > tbody > tr > :is(td,th) {\n background:transparent!important;color:inherit;box-shadow:none!important;border:0!important;\n}\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-block {\n width:100%!important;max-width:100%;min-width:0;margin:0!important;padding:0!important;float:none;\n}\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-heading {\n font:600 12px/1.4 system-ui,sans-serif;color:var(--msw-muted)!important;\n background:transparent!important;padding:0 0 6px!important;margin:0!important;border:0!important;\n}\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-table {\n display:block;width:100%!important;max-width:100%;min-width:0;border-spacing:0;\n margin:0;padding:0;table-layout:auto;\n}\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-table > tbody {\n display:block;min-width:0;width:100%;\n}\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-row {\n display:flex;flex-wrap:wrap;justify-content:flex-start;align-items:center;\n gap:8px;min-width:0;max-width:100%;width:100%;\n}\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th) {\n display:block;flex:0 1 auto;min-width:0;max-width:100%;width:auto!important;\n padding:2px 0!important;vertical-align:middle;white-space:normal;\n}\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th) > :is(div,span):not(.slider):not(:has(.slider)) {\n min-width:0;max-width:100%;\n}\n/* Native Slider nicht in die MSwitch-Flexbreite zwingen: die FHEMWEB-\n   Originalbreite und die dafuer berechnete Griffposition bleiben erhalten. */\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th):has(.slider) {\n flex:0 0 auto;\n}\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th) > a,\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-row :is(.col1,.col2,.col3) > a {\n display:inline-flex;align-items:center;justify-content:center;gap:6px;min-height:32px;\n padding:5px 10px;border:1px solid var(--msw-border);border-radius:6px;\n color:var(--msw-accent);background:var(--msw-bg);text-decoration:none;box-sizing:border-box;\n}\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-row a:hover {color:var(--msw-accent);text-decoration:underline}\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-row :is(a,input,button,select):focus-visible {\n outline:2px solid var(--msw-accent);outline-offset:2px;\n}\n#msw-modern-root .msw-modern-native-overview .msw-native-overview-row :is(input,select,button) {max-width:100%}\n@media (max-width:720px) {\n #msw-modern-root .msw-modern-native-overview {padding:8px}\n #msw-modern-root .msw-modern-native-overview .msw-native-overview-row {gap:6px}\n #msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th) > a,\n #msw-modern-root .msw-modern-native-overview .msw-native-overview-row :is(.col1,.col2,.col3) > a {\n  min-height:44px;font-size:16px;line-height:1.25;padding:6px 10px;\n }\n #msw-modern-root .msw-modern-native-overview .msw-native-overview-row :is(input[type=\"button\"],button,select) {min-height:44px;font-size:16px}\n}\n/* eigenstaendige Karte.\n   Keine speziellen Eingriffe in die frei definierten Tabellen/Widgets des Benutzers. */\n#msw-modern-root .msw-modern-systemextension {\n margin:0 0 14px;min-width:0;max-width:100%;overflow-x:auto;\n background:var(--msw-card);color:var(--msw-ink);border-color:var(--msw-border);\n}\n@media (max-width:720px) {\n #msw-modern-root .msw-modern-systemextension {padding:8px}\n}\n@media (max-width:720px) {\n #msw-modern-root .msw-modern-tabs {\n  display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:7px;padding:7px;\n }\n #msw-modern-root .msw-modern-tabs button.msw-tab-lock-all {\n  grid-column:1/-1;flex-direction:row;min-height:44px;width:100%;margin:0;\n  gap:8px;justify-content:center;padding:7px 10px;font-size:13px;\n }\n #msw-modern-root .msw-modern-tabs button[data-msw-tab] {\n  display:flex;align-items:center;justify-content:space-between;gap:5px;\n  min-height:48px;min-width:0;width:100%;margin:0;padding:8px;\n  font-size:clamp(12px,3.8vw,14px);line-height:1.25;text-align:left;\n  white-space:normal;overflow-wrap:anywhere;border-color:var(--msw-border);\n }\n #msw-modern-root .msw-modern-tabs button[data-msw-tab=\"actions\"]:last-child {grid-column:1/-1}\n #msw-modern-root .msw-modern-tabs .msw-tab-lock-hint {\n  position:static;transform:none;flex:0 0 auto;gap:3px;white-space:nowrap;\n }\n /* Trigger-Zellen: die Breite der Zelle selbst statt nur des Eingabefelds setzen.\n    FHEMWEB-Mobilstyles koennen die Tabellenzelle sonst stark verschmaelern. */\n #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field {\n  width:100%;min-width:0;max-width:100%;\n }\n #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td.msw-trig-input {\n  display:block!important;grid-column:1/-1;width:100%!important;min-width:0!important;\n  max-width:100%!important;justify-self:stretch;box-sizing:border-box;\n }\n #msw-modern-root .msw-modern-trigger-form td.msw-trig-input :is(input[type=\"text\"],select) {\n  width:100%!important;max-width:100%!important;min-width:0!important;\n }\n #msw-modern-root .msw-modern-trigger-form[style*=\"collapse\"],\n #msw-modern-root .msw-modern-trigger-form tr[style*=\"collapse\"] {display:none!important}\n}\n@media (max-width:330px) {\n #msw-modern-root .msw-modern-tabs {grid-template-columns:minmax(0,1fr)}\n}\n@media (max-width:720px) {\n /* Die dritte und vierte Spalte fallen unter FHEMWEB-Mobilregeln.\n    Diese Zellen sind Teil des modernen Grids und muessen bedienbar bleiben. */\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {\n  grid-template-columns:auto minmax(0,1fr) 44px;\n }\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check > td.msw-evt-control,\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual > td.msw-evt-control {\n  display:flex!important;visibility:visible!important;width:100%!important;\n  min-width:0!important;max-width:100%!important;justify-self:stretch;\n  box-sizing:border-box;\n }\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check > td.msw-evt-control {\n  padding:0;align-items:center;justify-content:center;grid-column:3;\n }\n #msw-modern-root .msw-modern-event-form td.msw-evt-control :is(#eventsave,#eventmonitor) {\n  display:inline-block!important;visibility:visible!important;\n  width:24px!important;height:24px!important;flex:0 0 24px;margin:0;\n }\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual > td.msw-evt-control {\n  grid-column:1/-1;flex-direction:column;align-items:stretch;\n }\n #msw-modern-root .msw-modern-event-form td.msw-evt-control :is(#add_event,#aw_addevent) {\n  width:100%!important;max-width:100%!important;min-width:0!important;\n }\n #msw-modern-root .msw-modern-triggerdetail-form > tbody > tr.msw-td-field > td.msw-td-source {\n  display:block!important;visibility:visible!important;width:100%!important;\n  min-width:0!important;max-width:100%!important;justify-self:stretch;\n }\n #msw-modern-root .msw-modern-triggerdetail-form > tbody > tr.msw-td-field > td.msw-td-control {\n  display:flex!important;visibility:visible!important;grid-area:control;\n  width:100%!important;min-width:0!important;max-width:100%!important;\n  justify-self:stretch;box-sizing:border-box;flex-direction:column;\n }\n #msw-modern-root .msw-modern-triggerdetail-form td.msw-td-control :is(select,input[readonly]) {\n  display:block!important;width:100%!important;min-width:0!important;\n  max-width:100%!important;box-sizing:border-box;\n }\n /* Elternzeilen, die zur Laufzeit ausgeblendet sind, niemals einblenden. */\n #msw-modern-root .msw-modern-event-form tr[style*=\"collapse\"],\n #msw-modern-root .msw-modern-triggerdetail-form tr[style*=\"collapse\"] {display:none!important}\n}\n@media (max-width:720px) {\n #msw-modern-root .msw-modern-actions > table[data-msw-details][name=\"noshowtask\"] {\n  width:100%!important;max-width:100%;margin:0 0 10px;border-spacing:0;\n }\n #msw-modern-root .msw-modern-actions > table[data-msw-details][name=\"noshowtask\"] > tbody,\n #msw-modern-root .msw-modern-actions > table[data-msw-details][name=\"noshowtask\"] > tbody > tr {\n  width:100%;min-width:0;\n }\n #msw-modern-root .msw-modern-actions > table[data-msw-details][name=\"noshowtask\"] > tbody > tr > td {\n  display:flex!important;flex-wrap:wrap;align-items:center;justify-content:space-between;\n  width:100%!important;min-width:0;max-width:100%;padding:8px!important;\n  font-size:0;line-height:0;white-space:normal!important;\n }\n #msw-modern-root .msw-modern-actions > table[data-msw-details][name=\"noshowtask\"] > tbody > tr > td > br,\n #msw-modern-root .msw-modern-actions > table[data-msw-details][name=\"noshowtask\"] + br {display:none}\n #msw-modern-root .msw-modern-actions > table[data-msw-details][name=\"noshowtask\"] > tbody > tr > td > input {\n  flex:0 0 calc((100% - 6px)/2);width:calc((100% - 6px)/2)!important;min-width:0;\n  max-width:100%;min-height:44px;margin:0 0 6px;padding:6px 5px;\n  font:inherit;font-size:13px;line-height:1.3;white-space:normal;overflow-wrap:anywhere;\n }\n #msw-modern-root .msw-modern-actions > table[data-msw-details][name=\"noshowtask\"] > tbody > tr > td > span:not(#mswitch-id-filter) {\n  flex:0 0 100%;width:100%;font-size:12px;line-height:1.4;\n  color:var(--msw-muted);font-weight:600;margin:3px 0 5px;\n }\n #msw-modern-root .msw-modern-actions > table[data-msw-details][name=\"noshowtask\"] #mswitch-id-filter {\n  display:flex;flex:0 0 100%;width:100%;min-width:0;gap:6px;\n  align-items:center;justify-content:flex-start;font-size:13px;line-height:1.3;\n }\n #msw-modern-root .msw-modern-actions > table[data-msw-details][name=\"noshowtask\"] #mswitch-id-filter input[type=\"button\"] {\n  min-height:44px;min-width:44px;max-width:100%;padding:6px 10px;margin:0;\n  border-radius:6px!important;font-size:13px;line-height:1.3;white-space:normal;\n }\n}\n@media (max-width:720px) {\n #msw-modern-root .msw-modern-actions > table[data-msw-details]:has(> tbody > tr > td > input[onclick*=\"formsubmit(\"]) {\n  width:100%!important;max-width:100%;margin:0;border-spacing:0;\n }\n #msw-modern-root .msw-modern-actions > table[data-msw-details]:has(> tbody > tr > td > input[onclick*=\"formsubmit(\"]) > tbody > tr > td {\n  display:block!important;width:100%!important;min-width:0;max-width:100%;\n  padding:8px!important;white-space:normal!important;text-align:left;\n }\n #msw-modern-root .msw-modern-actions > table[data-msw-details] > tbody > tr > td > input[onclick*=\"formsubmit(\"] {\n  display:block;width:100%!important;max-width:100%;min-height:44px;\n  margin:0 0 8px;white-space:normal;\n }\n #msw-modern-root .msw-modern-actions > table[data-msw-details] #sort {\n  display:block!important;width:100%!important;min-width:0!important;\n  max-width:100%!important;min-height:44px;font-size:16px;margin:4px 0 0;\n }\n #msw-modern-root .msw-modern-diagnostic {\n  grid-template-columns:minmax(0,40%) minmax(0,1fr);gap:8px 10px;\n }\n #msw-modern-root .msw-modern-diagnostic > dt,\n #msw-modern-root .msw-modern-diagnostic > dd {min-width:0;overflow-wrap:anywhere}\n /* last_exec_cmd ist der letzte Statuswert und kann sehr lang werden. */\n #msw-modern-root .msw-modern-diagnostic > dt:last-of-type,\n #msw-modern-root .msw-modern-diagnostic > dd:last-of-type {grid-column:1/-1}\n #msw-modern-root .msw-modern-diagnostic > dt:last-of-type {\n  border-top:1px solid var(--msw-border);padding-top:8px;margin-top:3px;\n }\n #msw-modern-root .msw-modern-diagnostic > dd:last-of-type {\n  padding:8px;border-radius:6px;background:var(--msw-bg);\n  font:13px/1.5 ui-monospace,SFMono-Regular,Consolas,monospace;\n  white-space:pre-wrap;overflow-wrap:anywhere;\n }\n}\n#msw-modern-root .msw-modern-tabs button.msw-disclosure-all {\n flex:0 0 auto;min-width:48px;display:inline-flex;flex-direction:column;\n align-items:center;justify-content:center;gap:4px;padding:4px 8px;\n margin-inline-end:3px;border-color:var(--msw-border);background:var(--msw-bg);\n color:var(--msw-accent);font-size:11px;line-height:1.2;font-weight:600;user-select:none;\n}\n#msw-modern-root .msw-modern-tabs button.msw-disclosure-all:hover {background:var(--msw-soft)}\n#msw-modern-root .msw-modern-tabs button.msw-disclosure-all:disabled {opacity:.55;cursor:default}\n#msw-modern-root .msw-modern-tabs button.msw-disclosure-all:focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}\n#msw-modern-root .msw-disclosure-icon {position:relative;display:inline-block;width:14px;height:13px;flex:0 0 14px}\n#msw-modern-root .msw-disclosure-icon::before,\n#msw-modern-root .msw-disclosure-icon::after {\n content:\"\";position:absolute;left:4px;width:6px;height:6px;\n border-right:1.5px solid currentColor;border-bottom:1.5px solid currentColor;\n transform:rotate(45deg);top:0;\n}\n#msw-modern-root .msw-disclosure-icon::after {top:5px}\n#msw-modern-root .msw-disclosure-all[data-msw-expanded=\"true\"] .msw-disclosure-icon::before,\n#msw-modern-root .msw-disclosure-all[data-msw-expanded=\"true\"] .msw-disclosure-icon::after {transform:rotate(225deg)}\n@media (max-width:720px) {\n #msw-modern-root .msw-modern-tabs button.msw-tab-lock-all,\n #msw-modern-root .msw-modern-tabs button.msw-disclosure-all {\n  grid-column:auto;display:inline-flex;flex-direction:row;align-items:center;\n  justify-content:center;gap:6px;min-height:44px;width:100%;margin:0;\n  padding:7px 6px;font-size:13px;white-space:normal;overflow-wrap:anywhere;\n }\n}\n#msw-modern-root .msw-modern-empty-note {\n margin:6px 0 2px;padding:10px 12px;border:1px solid var(--msw-border);\n border-inline-start:3px solid var(--msw-accent);border-radius:6px;\n background:var(--msw-bg);color:var(--msw-muted);font-size:13px;\n line-height:1.55;overflow-wrap:anywhere;min-width:0;max-width:100%;\n}\n/* f18: #content.slim table.block tr td:nth-child(n+3) blendet im\n   Portrait-Modus die nativen webCmd-Spalten aus. Nur die verschobene\n   DeviceOverview davon ausnehmen, ohne andere Tabellen zu beeinflussen. */\n@media (max-width:720px) {\n #content #msw-modern-root .msw-modern-native-overview table.msw-native-overview-table > tbody > tr.msw-native-overview-row > td:nth-child(n+3):not([hidden]),\n #content #msw-modern-root .msw-modern-native-overview table.msw-native-overview-table > tbody > tr.msw-native-overview-row > td:has(> .col3):not([hidden]) {\n  display:block!important;visibility:visible!important;width:auto!important;min-width:0;max-width:100%;\n }\n #content #msw-modern-root .msw-modern-native-overview tr.msw-native-overview-row > td > .col3:not([hidden]) {\n  display:block!important;visibility:visible!important;width:auto!important;max-width:100%;\n }\n}\n/* Event-Verteiler: dieselben zentralen MSwitch-Farben und Bedienelemente.\n   Die FHEMWEB-Altstyles (auch native Button-Verlaeufe) nur hier neutralisieren.\n   Selektoren greifen auch fuer aus rawcode erzeugte und per XHR nachgeladene Zeilen.\n   ID-Farbe bleibt ueber das vorhandene Inline-Attribut und onchange erhalten. */\n#msw-modern-root #Distributor {color:var(--msw-ink);min-width:0;max-width:100%}\n#msw-modern-root #Distributor > table {width:100%;margin:0;border-spacing:0}\n#msw-modern-root #Distributor > table > tbody > tr > td {vertical-align:middle}\n#msw-modern-root #Distributor :is(select,input[type=\"text\"],textarea) {\n font:inherit;font-size:13px;line-height:1.3;min-height:32px;min-width:0;max-width:100%;\n padding:6px 9px;border:1px solid var(--msw-border)!important;border-radius:5px!important;\n background:var(--msw-card)!important;color:var(--msw-ink)!important;\n box-shadow:none!important;vertical-align:middle;\n}\n#msw-modern-root #Distributor select {appearance:auto}\n#msw-modern-root #Distributor select option {background:var(--msw-card);color:var(--msw-ink)}\n#msw-modern-root #Distributor :is(input[type=\"button\"],button.msw-modern-control):not(#aw_dist,.msw-context-help) {\n appearance:none;font:inherit;font-size:12px;line-height:1.3;font-weight:400;\n min-height:32px;padding:5px 8px;max-width:100%;vertical-align:middle;\n background:var(--msw-card)!important;color:var(--msw-ink)!important;\n border:1px solid var(--msw-border)!important;border-radius:5px!important;\n box-shadow:none!important;text-shadow:none!important;cursor:pointer;\n}\n#msw-modern-root #Distributor :is(input[type=\"button\"],button.msw-modern-control):not(#aw_dist,.msw-context-help):not(:disabled):hover {\n background:var(--msw-soft)!important;\n}\n#msw-modern-root #Distributor input#aw_dist {\n appearance:none;min-height:32px;box-shadow:none!important;text-shadow:none!important;vertical-align:middle;\n}\n#msw-modern-root #Distributor :is(input[type=\"button\"],button.msw-modern-control):disabled {opacity:.55;cursor:default}\n#msw-modern-root #Distributor input[type=\"checkbox\"] {accent-color:var(--msw-accent);width:20px;height:20px;margin:0;vertical-align:middle;cursor:pointer}\n#msw-modern-root #Distributor :is(input,select,textarea,button):focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}\n#msw-modern-root #Distributor :is(.msw-dist-event-label,.msw-dist-id-label,.msw-dist-cmd-label) {color:var(--msw-muted);font-weight:600}\n#msw-modern-root #Distributor .msw-dist-header-label {font-weight:600}\n /* Mobile Event-Zuordnung: jede bestehende oder neu angelegte Zeile als Karte.\n   Originale IDs, Werte, Handler und ID-Farbe bleiben erhalten. */\n@media (max-width:720px) {\n #msw-modern-root #Distributor,\n #msw-modern-root #Distributor > table,\n #msw-modern-root #Distributor > table > tbody {\n  display:block;width:100%!important;min-width:0;max-width:100%;margin:0;padding:0;border:0;border-spacing:0;\n }\n #msw-modern-root #Distributor > table > tbody > tr {\n  display:block;width:100%;min-width:0;max-width:100%;margin:0 0 10px;padding:0;\n }\n #msw-modern-root #Distributor > table > tbody > tr > td {\n  display:block!important;width:100%!important;min-width:0;max-width:100%;padding:0!important;\n  white-space:normal!important;border:0;\n }\n #msw-modern-root #Distributor > table > tbody > tr:not(:has(input,select,button)) {display:none!important}\n #msw-modern-root #Distributor .msw-dist-gap {display:none}\n #msw-modern-root #Distributor > table > tbody > tr:has(#aw_dist1) > td {\n  display:grid!important;grid-template-columns:minmax(0,1fr);gap:8px;align-items:center;\n }\n #msw-modern-root #Distributor > table > tbody > tr:has(#aw_dist1):has(input.msw-context-help) > td {\n  grid-template-columns:auto minmax(0,1fr);\n }\n #msw-modern-root #Distributor .msw-dist-header-label {font-weight:600;min-width:0;overflow-wrap:anywhere}\n #msw-modern-root #Distributor #aw_dist1 {grid-column:1/-1;width:100%;min-height:44px}\n #msw-modern-root #Distributor > table > tbody > tr:has(> td[id^=\"line1-\"] select) {\n  border:1px solid var(--msw-border);border-radius:8px;padding:10px;background:var(--msw-bg)!important;\n }\n #msw-modern-root #Distributor > table > tbody > tr > td[id^=\"line1-\"] {\n  display:flex!important;flex-direction:column;align-items:stretch;gap:6px;margin-bottom:10px;\n }\n #msw-modern-root #Distributor > table > tbody > tr > td[id^=\"line2-\"] {\n  display:grid!important;grid-template-columns:repeat(2,minmax(0,1fr));gap:6px 8px;align-items:stretch;\n }\n #msw-modern-root #Distributor :is(.msw-dist-event-label,.msw-dist-id-label,.msw-dist-cmd-label) {\n  font-size:12px;line-height:1.35;font-weight:600;color:var(--msw-muted);\n }\n #msw-modern-root #Distributor .msw-dist-id-label {grid-area:1/1}\n #msw-modern-root #Distributor .msw-dist-cmd-label {grid-area:1/2}\n #msw-modern-root #Distributor select[id^=\"ideventID\"] {grid-area:2/1}\n #msw-modern-root #Distributor select[id^=\"ideventCMD\"] {grid-area:2/2}\n #msw-modern-root #Distributor button.msw-modern-route {grid-area:3/1}\n #msw-modern-root #Distributor input[onclick^=\"deletedistributor(\"] {grid-area:3/2}\n #msw-modern-root #Distributor :is(select,input[type=\"text\"],textarea,input[type=\"button\"],button.msw-modern-route) {\n  min-height:44px;min-width:0;max-width:100%;font-size:14px;white-space:normal;\n }\n #msw-modern-root #Distributor :is(input[type=\"button\"],button.msw-modern-control):not(#aw_dist,.msw-context-help) {min-height:44px;font-size:14px}\n #msw-modern-root #Distributor :is(select,input[type=\"text\"],textarea) {font-size:16px}\n #msw-modern-root #Distributor input[type=\"checkbox\"] {width:24px;height:24px}\n #msw-modern-root #Distributor :is(select,button.msw-modern-route,input[onclick^=\"deletedistributor(\"]) {width:100%!important;margin:0!important}\n #msw-modern-root #Distributor select[id^=\"ideventNR\"] {font-size:16px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}\n #msw-modern-root #Distributor > table > tbody > tr:has(#aw_dist) {border-top:1px solid var(--msw-border);padding-top:10px;margin-bottom:0}\n #msw-modern-root #Distributor #aw_dist {width:100%;min-height:44px}\n}\n/* DeviceOverview im Handy-Hochformat mittig ausrichten.\n   Auch bei Umbruch jede Zeile zentrieren, Slider-Geometrie unveraendert. */\n@media (max-width:720px) and (orientation:portrait) {\n #msw-modern-root .msw-modern-native-overview .msw-native-overview-row {\n  justify-content:center;\n }\n #msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th):not(:has(.slider)),\n #msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th) > :is(.col1,.col2,.col3,.dval):not(:has(.slider)) {\n  text-align:center!important;\n }\n}\n#msw-modern-root input[type=\"button\"].msw-context-help {\n box-sizing:border-box!important;flex:0 0 auto;min-width:32px!important;width:32px!important;\n max-width:32px!important;height:32px!important;min-height:32px!important;\n margin:0!important;padding:0!important;border:0!important;border-radius:8px!important;\n color:var(--msw-accent)!important;background:transparent!important;background-image:none!important;\n box-shadow:none!important;font:400 25px/1 Arial,system-ui,sans-serif!important;\n text-align:center;vertical-align:middle;cursor:pointer;\n}\n#msw-modern-root input[type=\"button\"].msw-context-help:hover {background:var(--msw-soft)!important}\n#msw-modern-root input[type=\"button\"].msw-context-help:focus-visible {outline:2px solid var(--msw-accent);outline-offset:-2px}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-helpcol {width:36px}\n#msw-modern-root .msw-modern-trigger-form:not(:has(.msw-context-help)) .msw-trig-helpcol {width:0}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-help {padding:0!important;text-align:right}\n#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {grid-template-columns:minmax(0,1fr) auto auto}\n#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual {grid-template-columns:minmax(0,37%) minmax(0,1fr) auto}\n#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual) > td.msw-evt-label {grid-area:1/1}\n#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual) > td.msw-evt-control {grid-area:1/2}\n#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual) > td.msw-evt-help {grid-area:1/3;justify-self:end;padding:0!important}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:minmax(0,37%) minmax(0,1fr) auto;grid-template-areas:\"action control help\" \"source control help\"}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-help {justify-self:end;padding:0!important}\n#msw-modern-root :is(.msw-evt-help,.msw-td-help,.msw-trig-help):not(:has(input.msw-context-help)) {padding:0!important}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) {grid-template-columns:minmax(0,1fr) auto}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:first-child {grid-column:2;grid-row:1;align-self:start;justify-self:end}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:nth-child(2) {grid-column:1;grid-row:1}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:nth-child(n+3) {grid-column:1}\n#msw-modern-root .msw-branch-repeat-fields > .msw-context-help,\n#msw-modern-root .msw-dev-status .msw-context-help {order:99;margin-left:auto!important}\n@media (max-width:720px) {\n #msw-modern-root input[type=\"button\"].msw-context-help {width:44px!important;min-width:44px!important;max-width:44px!important;height:44px!important;min-height:44px!important}\n #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field {grid-template-columns:minmax(0,1fr) auto}\n #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td:first-child {grid-area:1/1}\n #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td.msw-trig-help:not(:has(input.msw-context-help)) {display:none!important}\n #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td.msw-trig-help:has(input.msw-context-help) {grid-area:1/2;display:block!important;visibility:visible!important;width:auto!important;justify-self:end}\n #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td.msw-trig-input {grid-row:2;grid-column:1/-1}\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {grid-template-columns:minmax(0,1fr) 32px auto}\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check > td.msw-evt-control {grid-area:1/2}\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual {grid-template-columns:minmax(0,1fr) auto}\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual > td.msw-evt-help {grid-area:1/2}\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual > td.msw-evt-control {grid-row:2;grid-column:1/-1}\n #msw-modern-root :is(.msw-evt-help,.msw-td-help):has(input.msw-context-help) {display:block!important;visibility:visible!important;width:auto!important;min-width:0!important;max-width:100%}\n #msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:minmax(0,1fr) auto;grid-template-areas:\"action help\" \"source help\" \"control control\"}\n #msw-modern-root #Distributor > table > tbody > tr:has(#aw_dist1):has(input.msw-context-help) > td {grid-template-columns:minmax(0,1fr) auto}\n #msw-modern-root #Distributor .msw-dist-header-label {grid-area:1/1}\n #msw-modern-root #Distributor #aw_dist1 {grid-row:2}\n #msw-modern-root #Distributor > table > tbody > tr:has(#aw_dist1) input.msw-context-help {grid-area:1/2;justify-self:end}\n}\n/* Context help: leading position */ \n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) {grid-template-columns:auto minmax(0,1fr)}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:first-child {grid-column:1;justify-self:start}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:nth-child(2),#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:nth-child(n+3) {grid-column:2}\n#msw-modern-root .msw-branch-editor input.msw-context-help {order:-1;margin-left:0!important}\n#msw-modern-root .msw-dev-status .msw-context-help {order:-1;margin-left:0!important}\n#msw-modern-root .msw-modern-device-form .msw-dev-status > td {background:transparent!important;box-shadow:none!important;border:0!important;padding:0!important;min-height:0!important;justify-content:flex-start}\n#msw-modern-root .msw-modern-device-form .msw-dev-status:not(:has(input:not(.msw-context-help))) > td {width:max-content;max-width:100%}\n@media (max-width:900px), (pointer:coarse) {\n#msw-modern-root .msw-modern-device-form .msw-dev-status:has(input.msw-context-help):not(:has(input:not(.msw-context-help))) {display:none!important}\n}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:auto minmax(0,37%) minmax(0,1fr);grid-template-areas:\"help action control\" \"help source control\"}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-help {justify-self:start}\n@media(max-width:720px) {\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:auto minmax(0,1fr);grid-template-areas:\"help action\" \"help source\" \"control control\"}\n}\n/* Desktop: Kontexthilfe links */\n@media (min-width:901px) and (pointer:fine) {\n#msw-modern-root .msw-modern-trigger-form colgroup {display:none}\n#msw-modern-root .msw-modern-trigger-form,#msw-modern-root .msw-modern-trigger-form > tbody {display:block;width:100%}\n#msw-modern-root .msw-modern-trigger-form > tbody > tr:not(.msw-trig-field) {display:block}\n#msw-modern-root .msw-modern-trigger-form > tbody > tr:not(.msw-trig-field) > td {display:block}\n#msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field {display:grid;grid-template-columns:36px minmax(0,35%) minmax(0,1fr);align-items:center}\n#msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td:first-child {grid-area:1/2}\n#msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td.msw-trig-input {grid-area:1/3;min-width:0}\n#msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td.msw-trig-help {grid-area:1/1;text-align:left;justify-self:start}\n#msw-modern-root .msw-modern-trigger-form .msw-trig-alert:has(td:empty),#msw-modern-root .msw-modern-trigger-form .msw-trig-optional:not(:has(input)) {display:none}\n#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {grid-template-columns:36px minmax(0,1fr) auto}\n#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual {grid-template-columns:36px minmax(0,35%) minmax(0,1fr)}\n#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual) > td.msw-evt-label {grid-area:1/2}\n#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual) > td.msw-evt-control {grid-area:1/3;min-width:0}\n#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual) > td.msw-evt-help {grid-area:1/1;justify-self:start}\n}\n/* Mobil: keine Kontexthilfe, normaler Zweigfluss */\n@media (max-width:900px), (pointer:coarse) {\n#msw-modern-root input.msw-context-help,#msw-modern-root input[type=\"button\"][onclick^=\"hilfe(\"],#msw-modern-root :is(.msw-evt-help,.msw-td-help,.msw-trig-help) {display:none!important}\n#msw-modern-root .msw-modern-actions > div[t=\"1\"][idnumber] {container-type:normal;contain:none!important;height:auto!important;max-height:none!important;overflow-x:auto;position:relative;clear:both;}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) {grid-template-columns:0 minmax(0,1fr)!important;column-gap:0!important}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr > td:first-child:has(input.msw-context-help) {display:none!important}\n#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:nth-child(n+2) {grid-column:2!important}\n#msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:minmax(0,1fr)!important;grid-template-areas:\"action\" \"source\" \"control\"!important}\n#msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field {grid-template-columns:minmax(0,1fr)!important}\n#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {grid-template-columns:minmax(0,1fr) auto!important}\n#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual {grid-template-columns:minmax(0,1fr)!important}\n#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual > td.msw-evt-label {grid-area:1/1/2/-1!important;min-width:0;width:100%;box-sizing:border-box;white-space:normal;word-break:normal}\n#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual > td.msw-evt-control {grid-area:2/1/3/-1!important;min-width:0}\n}\n/* Eventliste: auf schmalen Displays Beschriftung und Bedienelemente im selben Feld. */\n@media(max-width:480px) {\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check:has(#eventsave) {grid-template-columns:minmax(0,1fr)!important}\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check:has(#eventsave) > td.msw-evt-label {grid-area:1/1}\n #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check:has(#eventsave) > td.msw-evt-control {grid-area:2/1;justify-content:flex-end}\n}\n.msw-native-settings-toggle {display:none}\n@media (max-width:720px) {\n #msw-modern-root > .msw-native-settings-toggle {\n  display:flex!important;position:static!important;float:none!important;clear:both;\n  width:100%!important;min-width:0;box-sizing:border-box;justify-content:center;\n  align-items:center;margin:-14px 0 0;padding:0;pointer-events:none;\n }\n /* Mitte 8 px unter der letzten Karte, mit freier Touchflaeche. */\n #msw-modern-root[data-msw-module-view=\"1\"]:has(> .msw-native-settings-toggle) > .msw-modern-systemextension {\n  margin-bottom:0;\n }\n #msw-modern-root > .msw-native-settings-toggle > button {\n  display:flex!important;align-items:center;justify-content:center;position:static!important;\n  float:none!important;transform:none!important;box-sizing:border-box;\n  width:44px!important;height:44px!important;min-width:44px!important;min-height:44px!important;\n  pointer-events:auto;\n  border:0!important;border-radius:0!important;box-shadow:none!important;\n  color:var(--msw-muted,currentColor)!important;background:transparent!important;\n  cursor:pointer;padding:0!important;margin:0!important;line-height:1!important;\n }\n #msw-modern-root > .msw-native-settings-toggle > button svg {flex:none;width:32px;height:32px;opacity:.15}\n #msw-modern-root > .msw-native-settings-toggle > button:is(:focus-visible,[aria-expanded=\"true\"]) svg {\n  color:var(--msw-accent,currentColor);opacity:1;\n }\n @media (hover:hover) {\n  #msw-modern-root > .msw-native-settings-toggle > button:hover svg {opacity:1;color:var(--msw-accent,currentColor)}\n }\n #msw-modern-root > .msw-native-settings-toggle > button:focus-visible {outline:2px solid var(--msw-accent,currentColor);outline-offset:2px}\n .msw-native-settings-panel {\n  display:flow-root!important;position:relative!important;float:none!important;clear:both;\n  width:100%!important;box-sizing:border-box;min-width:0;max-width:100%;\n  margin:8px 0 12px!important;padding:10px 8px;border:1px solid var(--msw-border,currentColor);\n  border-radius:10px;background:var(--msw-card,transparent);color:var(--msw-ink,inherit);\n  overflow-x:auto;overflow-wrap:anywhere;\n }\n .msw-native-settings-spacer {display:none!important}\n #content .msw-native-command-card {\n  display:flex!important;flex-direction:column!important;align-items:stretch!important;gap:0!important;\n  position:relative!important;float:none!important;clear:both;\n  width:100%!important;box-sizing:border-box;min-width:0;max-width:100%;\n  margin:8px 0 0!important;padding:7px 10px!important;\n  border:1px solid var(--msw-border,currentColor);border-radius:10px;\n  background:var(--msw-card,transparent);color:var(--msw-ink,inherit);\n  overflow-wrap:anywhere;font-family:system-ui,-apple-system,BlinkMacSystemFont,\"Segoe UI\",sans-serif;\n  font-size:12px!important;line-height:1.35!important;\n }\n #content .msw-native-command-card > :is(div,form,table) {\n  display:flow-root!important;position:relative!important;float:none!important;clear:both;\n  width:100%!important;min-width:0;max-width:100%;box-sizing:border-box;margin:0!important;\n }\n #content .msw-native-command-card > table {display:table!important}\n #content .msw-native-command-card :is(div,form)[cmd] {\n  display:flow-root!important;position:relative!important;float:none!important;clear:both;\n  width:100%!important;box-sizing:border-box;min-width:0;max-width:100%;\n  padding:7px 0!important;margin:0!important;border:0!important;border-radius:0!important;\n  background:transparent!important;overflow-wrap:anywhere;font-size:12px!important;\n  line-height:1.35!important;color:var(--msw-muted,inherit);\n }\n #content .msw-native-command-card :is(div,form)[cmd]+:is(div,form)[cmd] {\n  border-top:1px solid var(--msw-border,currentColor)!important;\n }\n #content .msw-native-command-card :is(div,form)[cmd] :is(select,textarea,input[type=\"text\"],input[type=\"number\"]):not(.slider *) {\n  box-sizing:border-box;min-width:0;max-width:100%;min-height:36px!important;\n  font-size:14px!important;line-height:1.3!important;color:var(--msw-accent,inherit)!important;\n  border:1px solid var(--msw-border,currentColor)!important;border-radius:6px!important;\n  background-color:var(--msw-bg,transparent)!important;padding:5px 8px!important;margin:3px 0!important;\n }\n #content .msw-native-command-card :is(div,form)[cmd] :is(select,textarea,input[type=\"text\"]):not(.slider *) {width:100%!important}\n #content .msw-native-command-card :is(div,form)[cmd] :is(input[type=\"submit\"],input[type=\"button\"])[value=\"set\" i],\n #content .msw-native-command-card :is(div,form)[cmd] :is(input[type=\"submit\"],input[type=\"button\"])[value=\"get\" i],\n #content .msw-native-command-card :is(div,form)[cmd] :is(input[type=\"submit\"],input[type=\"button\"])[value=\"attr\" i],\n #content .msw-native-command-card :is(div,form)[cmd] > button {\n  min-height:34px!important;min-width:48px!important;padding:4px 9px!important;\n  margin:0 6px 3px 0!important;border:1px solid var(--msw-border,currentColor)!important;\n  border-radius:6px!important;background:var(--msw-soft,transparent)!important;color:var(--msw-accent,inherit)!important;\n  font-size:13px!important;font-weight:650!important;line-height:1.25!important;\n }\n #content .msw-native-command-card :is(div,form)[cmd] a {color:var(--msw-accent,inherit);font-weight:600}\n #content .msw-native-command-card :is(div,form)[cmd] .slider input {min-height:0}\n #content .msw-native-command-card > .msw-help-toolbar-modern {\n  display:grid!important;grid-template-columns:repeat(3,minmax(0,1fr));gap:5px!important;\n  border:0!important;border-top:1px solid var(--msw-border,currentColor)!important;\n  border-radius:0!important;background:transparent!important;padding:7px 0 0!important;\n }\n #content .msw-native-command-card > .msw-help-toolbar-modern input[type=\"button\"] {\n  min-height:34px!important;font-size:11px!important;padding:4px 2px!important;\n  color:var(--msw-accent,inherit)!important;border:0!important;background:transparent!important;\n }\n .msw-native-settings-panel .msw-native-footer {\n  display:flow-root!important;float:none!important;clear:both;box-sizing:border-box;\n  width:100%;margin:6px 0 0;padding:8px 0 0;border-top:1px solid var(--msw-border,currentColor);\n  font-size:13px;line-height:1.5;\n }\n .msw-native-settings-panel .msw-native-footer > :is(a,label,select) {display:block;max-width:100%;margin:4px 0}\n .msw-native-settings-panel .msw-native-footer select {min-height:36px;max-width:100%}\n .msw-native-settings-panel.msw-native-settings-closed {display:none!important}\n .msw-native-settings-panel > :is(div,form,table) {max-width:100%;min-width:0;box-sizing:border-box}\n .msw-native-settings-panel :is(input:not([type=\"checkbox\"]):not([type=\"radio\"]),select,textarea) {max-width:100%;box-sizing:border-box}\n}\n#msw-modern-root .msw-target-choice {width:min(540px,calc(100vw - 20px));max-width:calc(100vw - 20px);max-height:92dvh}\n#msw-modern-root .msw-target-choice :is(header,div,label,details,small,span){overflow-wrap:anywhere;min-width:0}\n#msw-modern-root .msw-target-choice .msw-repair-head {padding:14px 16px 10px;gap:3px}\n#msw-modern-root .msw-target-choice .msw-repair-head strong {font-weight:400;font-size:14px}\n#msw-modern-root .msw-target-choice .msw-repair-body {padding:0 14px 10px;gap:0;scroll-padding-top:62px}\n#msw-modern-root .msw-target-choice .msw-repair-body>*{flex:none}\n#msw-modern-root .msw-target-choice details{font-size:14px;line-height:1.55;padding:9px 0}\n#msw-modern-root .msw-target-choice summary{cursor:pointer;color:var(--msw-accent);font-weight:600}\n#msw-modern-root .msw-target-choice .msw-pick-search{box-sizing:border-box;position:sticky;top:0;z-index:1;align-self:stretch;width:100%;margin:0 0 6px;padding:10px 12px;min-height:44px;font-size:16px;border:1px solid var(--msw-border,#aaa);border-radius:7px;background:var(--msw-card,Canvas);color:inherit}\n#msw-modern-root .msw-target-choice .msw-pick-row{display:grid;grid-template-columns:18px minmax(0,1fr) auto;align-items:center;gap:3px 9px;width:100%;margin:0;min-height:48px;box-sizing:border-box;padding:10px 8px;text-align:left;background:transparent;box-shadow:none;color:inherit;font:inherit;line-height:1.35;white-space:normal;border:0;border-bottom:1px solid var(--msw-border,#ddd);border-radius:0}\n#msw-modern-root .msw-target-choice .msw-pick-row::before{content:'';border:1px solid currentColor;width:15px;height:15px;border-radius:50%;opacity:.55}\n#msw-modern-root .msw-target-choice .msw-pick-row[aria-pressed=true]{background:rgba(70,140,75,.14);border-radius:7px}\n#msw-modern-root .msw-target-choice .msw-pick-row[aria-pressed=true]::before{background:var(--msw-accent,#286537);box-shadow:inset 0 0 0 3px var(--msw-card,Canvas);opacity:1;color:var(--msw-accent,#286537)}\n#msw-modern-root .msw-target-choice .msw-pick-meta{grid-column:2/-1;font-size:12px;opacity:.8}\n#msw-modern-root .msw-target-choice :is(.msw-pick-used,.msw-pick-hint){grid-column:3;font-size:11px;border-radius:5px;padding:3px 5px;background:rgba(198,140,23,.18)}\n#msw-modern-root .msw-target-choice .msw-pick-hint{background:rgba(70,140,75,.14)}\n#msw-modern-root .msw-target-choice [hidden]{display:none!important}\n#msw-modern-root .msw-target-choice .msw-target-remove{background:transparent;color:inherit;border:none;text-decoration:underline;text-underline-offset:3px;font-size:14px;margin:6px auto 0;padding:5px 12px;min-height:44px}\n#msw-modern-root .msw-target-choice .msw-repair-footer {display:grid;grid-template-columns:1fr 1.4fr;padding:10px 12px;gap:7px}\n#msw-modern-root .msw-target-choice .msw-repair-footer button{font-size:14px;min-width:0;white-space:normal;margin:0;padding:6px}\n#msw-modern-root .msw-target-choice .msw-repair-footer small {grid-column:1/-1;font-size:13px;line-height:1.35}\n#msw-modern-root .msw-target-choice .msw-repair-footer small:empty{display:none}\n#msw-modern-root .msw-target-choice button:disabled{opacity:.5}\n";
        if(style.dataset.desktop==='1')sheet=sheet.replace(/@media\s*[^{]*(?:max-width|pointer\s*:\s*coarse)[^{]*\{/g,'@media not all {'); // MSW_RELEASE_TEMP
        style.textContent=sheet;
    }
    node.mswBound=true;
    (function(texts,mswReportStrings){
    var root = document.getElementById('msw-modern-root');
    if (!root) return;
    var jump7=root.hasAttribute('data-msw-jump7');
    if (jump7) {
        var cleanURL=new URL(location.href);
        cleanURL.searchParams.delete('mswDiag7');
        history.replaceState(history.state,'',cleanURL.href);
    }
    function focusJumpLog() {
        var log=root.querySelector('.msw-modern-debug-details');
        if(!jump7 || !log || !root.isConnected)return;
        log.open=true;
        requestAnimationFrame(function(){
            if(log.isConnected && log.open && root.hasAttribute('data-msw-diag-view'))
                log.scrollIntoView({block:'start',behavior:'instant'});
        });
    }
    var mswAbort=new AbortController(),mswExports={};
    function mswListen(target,type,fn,opts){
        target.addEventListener(type,fn,Object.assign({},typeof opts==='boolean'?{capture:opts}:opts,{signal:mswAbort.signal}));
    }
    var mswDetach=new MutationObserver(function(){
        if(root.isConnected)return;
        mswDetach.disconnect();mswAbort.abort();
        if(window.mswReleaseIdFilter && !document.getElementById('msw-modern-root'))window.mswReleaseIdFilter();
        if(themeObserver)themeObserver.disconnect();
        if(triggerDistributorObserver)triggerDistributorObserver.disconnect();
        if(branchObserver)branchObserver.disconnect();
        actions().forEach(function(row){if(row.mswCleanup)row.mswCleanup()});
        Object.keys(mswExports).forEach(function(k){if(window[k]===mswExports[k])delete window[k]});
    });
    mswDetach.observe(document.body,{childList:true,subtree:true});

    if (!root) return;
    // One-shot diagnostic: only the current run is polled; server owns the lock.
    (function () {
        var device = root.getAttribute('data-msw-device');
        var german = root.getAttribute('data-language') === 'de';
        var duration = root.querySelector('[data-msw-duration]');
        var onlyScan = root.querySelector('[data-msw-scan-only]');
        if(onlyScan && duration)onlyScan.onchange=function(){duration.disabled=onlyScan.checked||active};
        var observing=false;
        var start = root.querySelector('[data-msw-diag8-start]');
        const knownButton=root.querySelector('#msw-known');
        if(start && device!=='MSwitch_Config'){
            let timer, pending=false;
            const onDiag=()=>root.isConnected && root.hasAttribute('data-msw-diag-view');
            function openView(action){
                if(!onDiag() || pending)return;
                pending=true;
                request('set '+device+' diag8View '+action).then(v=>{
                    if(!onDiag() || v.error)return;
                    syncKnown(v);
                    clearTimeout(timer);
                    if(Number(v.temporary))timer=setTimeout(()=>openView('renew'),20000);
                }).catch(()=>{if(onDiag())timer=setTimeout(()=>openView(action),5000)})
                  .finally(()=>{pending=false});
            }
            function enter(){
                clearTimeout(timer);
                if(!onDiag())return;
                const log=start.closest('details');
                if(log)log.open=true;
                openView('open');
            }
            const watch=new MutationObserver(enter);
            watch.observe(root,{attributes:true,attributeFilter:['data-msw-diag-view']});
            mswAbort.signal.addEventListener('abort',()=>{watch.disconnect();clearTimeout(timer)});
            mswListen(root,'click',e=>{
                if(e.target.closest('[data-msw-tab="diagnosis"],#msw-known'))enter();
            });
            mswListen(window,'pageshow',e=>{if(e.persisted)enter()});
            mswListen(window,'pagehide',()=>clearTimeout(timer));
            if(jump7)queueMicrotask(enter);
        }
        if(knownButton)mswListen(knownButton,'click',function(){
            const log=root.querySelector('.msw-modern-debug-details');
            const moduleView=root.getAttribute('data-msw-module-view')==='1';
            if(!log || !start || (!moduleView && !availableTabs().includes('diagnosis'))){
                // Der Befund kann erst nach dem Aufbau der Seite eingetroffen sein.
                const url=new URL(location.pathname,location.href);
                url.searchParams.set('detail',device);
                url.searchParams.set('mswDiag7','1');
                window.open(url.href,'_blank','noopener');
                return;
            }
            if(!moduleView){
                activate('diagnosis');
                if(statisticsDetails && !respectDisclosureState)statisticsDetails.open=true;
                refreshStatistics();
            }
            root.setAttribute('data-msw-diag-view','');
            log.open=true;
            initSupport();
            requestAnimationFrame(()=>{
                if(!log.isConnected || !root.hasAttribute('data-msw-diag-view'))return;
                const controls=log.querySelector('.msw-diag-actions');
                (controls || log).scrollIntoView({block:'center',behavior:'instant'});
            });
        });
        function syncKnown(v){
            if(!v||!knownButton)return;
            knownButton.hidden=!v.known;
            const badge=root.querySelector('[data-log-badge]');
            if(!badge||active)return;
            const mode=String(v.mode);
            badge.previousElementSibling.textContent='Debug '+mode;
            badge.textContent='Log-Level '+v.level;
            if(logArea){
                logArea.dataset.mswLevel=v.level;
                if(v.treeEligible!=null)logArea.dataset.mswTreeEligible=String(v.treeEligible);
                logArea.mswSyncTree?.();
            }
            if(start)start.hidden=!Number(v.eligible);
            if(duration)duration.parentElement.hidden=!Number(v.eligible);
            if(onlyScan)onlyScan.parentElement.hidden=!Number(v.eligible);
            const note=root.querySelector('.msw-debug-note');
            if(note && Number(v.temporary))note.textContent=(window.MSwitch_UI_Texts?.diag_known_note||'Debug 3 · Level 8')+(Number(v.simulation)?' Simulation bleibt aktiv.':'');
            else if(note && (note.dataset.known || note.textContent.includes('Bekannter Fehler') || note.textContent===window.MSwitch_UI_Texts?.diag_known_note))note.textContent='Es gelten wieder die Geräteattribute.';
            if(note)note.dataset.known=Number(v.temporary)?'1':'';
        }
        var fix = root.querySelector('[data-msw-diag8-fix]');
        var fixLabel = fix ? fix.value : '';
        function updateRepairButton(remaining, locked) {
            if (!fix) return;

            var count = Number(remaining);
            var visible = Number.isInteger(count) && count > 0;
            fix.value = fixLabel + (visible ? ' (' + count + ')' : '');
            fix.disabled = !!locked;
            fix.hidden = !visible;
        }
        var download = root.querySelector('[data-msw-diag8-download]');
        var status = root.querySelector('[data-msw-diag8-status]');
        var modal = root.querySelector('[data-msw-diag8-modal]');
        var modalText = modal && modal.querySelector('[data-msw-diag8-message]');
        if (!modal || !device) return;
        var controls = modal.querySelector('[data-msw-diag8-controls]');
        var stop = modal.querySelector('[data-msw-diag8-stop]');
        var pendingStop = null;
        // Position only. Native modal focus and the server lock stay in place.
        var grip=root.querySelector('#msw-diag-title');
        if (grip) {
            var drag=null, moved=false;
            function place(x,y) {
                var rect=modal.getBoundingClientRect();
                var w=document.documentElement.clientWidth, h=document.documentElement.clientHeight;
                modal.style.position='fixed';
                modal.style.margin='0';
                modal.style.right=modal.style.bottom='auto';
                modal.style.left=Math.max(0,Math.min(w-rect.width,x))+'px';
                modal.style.top=Math.max(0,Math.min(h-rect.height,y))+'px';
                moved=true;
            }
            function centerDialog() {
                drag=null; moved=false;
                ['position','margin','left','top','right','bottom'].forEach(function (k) {modal.style.removeProperty(k);});
            }
            grip.addEventListener('pointerdown',function (e) {
                if (drag || !e.isPrimary || e.button!==0) return;
                var r=modal.getBoundingClientRect();
                grip.setPointerCapture(e.pointerId);
                drag={id:e.pointerId,x:e.clientX-r.left,y:e.clientY-r.top};
            });
            grip.addEventListener('pointermove',function (e) {
                if (drag && drag.id===e.pointerId) place(e.clientX-drag.x,e.clientY-drag.y);
            });
            ['pointerup','pointercancel','lostpointercapture'].forEach(function (type) {
                grip.addEventListener(type,function (e) {
                    if (drag && drag.id===e.pointerId) drag=null;
                });
            });
            grip.addEventListener('keydown',function (e) {
                if (e.key==='Home') {e.preventDefault();centerDialog();return;}
                var delta={ArrowLeft:[-1,0],ArrowRight:[1,0],ArrowUp:[0,-1],ArrowDown:[0,1]}[e.key];
                if (!delta) return;
                e.preventDefault();
                var r=modal.getBoundingClientRect(), step=e.shiftKey?60:12;
                place(r.left+step*delta[0],r.top+step*delta[1]);
            });
            function keepVisible() {
                if (!modal.open || !moved) return;
                var r=modal.getBoundingClientRect();
                place(r.left,r.top);
            }
            mswListen(window,'resize',keepVisible);
            if (window.ResizeObserver) new ResizeObserver(keepVisible).observe(modal);
            modal.addEventListener('close',centerDialog);
        }
        var liveBox=root.querySelector('#activelog'), previousLive=null;
        // The modal stays open. Forward only scrolling over the exposed log.
        var logArea=root.querySelector('textarea#log'), followLog=root.querySelector('#autoscroll');
        if(logArea&&device!=='MSwitch_Config'&&typeof mswReportStrings!=='undefined'){
            const toolbar=logArea.closest('details')?.querySelector('.msw-debug-actions');
            if(toolbar){
                // Live-Baum bei aktivem Debug nachladen.
                let syncLive=null,loadingLive=false,liveLoadFailed=false;
                logArea.mswSyncTree=()=>{
                    if(syncLive){syncLive();return}
                    if(loadingLive||liveLoadFailed||logArea.dataset.mswLevel!=='8'||logArea.dataset.mswTreeEligible!=='1')return;
                    loadingLive=true;
                    import(FW_root+'/pgm2/MSwitch_Diagnose.js?v=20261230f').then(ui=>{
                        if(!logArea.isConnected)return;
                        syncLive=ui.bindLive(toolbar,logArea,liveBox,mswReportStrings);
                        syncLive();
                    }).catch(()=>{liveLoadFailed=true}).finally(()=>{loadingLive=false});
                };
                logArea.mswSyncTree();
            }
        }
        // Befundziele bleiben nur im geoeffneten Device. Keine schreibenden Befehle.
        const links=document.createElement('div');
        links.className='msw-finding-links';
        if(logArea)logArea.before(links);
        let findings=[], findingRun='';
        function locate(f){
            const m=/^Zweig (.+?) \(ID ([^)]+)\)(?: CMD([12]))?(.*)$/.exec(f.where);
            let field,row;
            if(m){
                const branch=m[1],side=m[3]==='2'?'off':'on';
                const named=key=>Array.from(document.getElementsByName(key+branch)).find(x=>root.contains(x)&&x.type!=='hidden');
                const edit=document.getElementById(branch+'-BUTTON');
                row=actions().find(x=>edit&&x.contains(edit));
                if(!row)return {};
                const id=named('idreihe');
                if(id && id.value && id.value!==m[2])return {};
                let key=/Bedingung/.test(m[4])?'condition'+side:/Argument|FreeCmd/.test(m[4])?'cmd'+side+'opt':
                  /^(DELAY_MODUS)/.test(f.code)?side+'atdelay':/^(DELAY_|AT_)/.test(f.code)?'timeset'+side:
                  /^REPEAT_/.test(f.code)?(f.code==='REPEAT_ANZAHL'?'repeatcount':'repeattime'):
                  f.code==='ZWEIG_ID_FORMAT'?'idreihe':m[3]?'cmd'+side:'';
                field=key&&named(key)||edit;
            }else{
                const tm=/^\.Trigger_time_([1-5])/.exec(f.where);
                const key=tm?['','timeon','timeoff','timeononly','timeoffonly','timeonoffonly'][tm[1]]:
                  {'.Trigger_condition':'triggercondition','.Trigger_on':'trigon','.Trigger_off':'trigoff','.Trigger_cmd_on':'trigcmdon','.Trigger_cmd_off':'trigcmdoff'}[f.where];
                field=key?root.querySelector('[data-msw-panel] [id="'+key+'"]'):null;
                if(!field&&f.where.startsWith('.Distributor'))field=root.querySelector('.msw-modern-distributor-details summary');
                if(!field&&f.where.startsWith('.Trigger'))field=root.querySelector('.msw-modern-trigger-details summary');
            }
            return {field,row,panel:field?.closest('[data-msw-panel]')};
        }
        function paint(){
            root.querySelectorAll('.msw-find-red').forEach(x=>x.classList.remove('msw-find-red'));
            for(const f of findings){
                const {field,row,panel}=locate(f);
                if(!field||!panel)continue;
                field.classList.add('msw-find-red');
                row?.querySelector('input[id$="-BUTTON"]')?.classList.add('msw-find-red');
                field.closest('details')?.querySelector('summary')?.classList.add('msw-find-red');
                root.querySelector('[data-msw-tab="'+panel.dataset.mswPanel+'"]')?.classList.add('msw-find-red');
            }
        }
        function go(f,reader){
            const {field,row,panel}=locate(f);
            if(!panel||!field||active){MSwitch_Dialog.notice('Feld nicht verfügbar oder Diagnose noch aktiv. '+f.where);return}
            if(reader?.open)reader.close();
            activate(panel.dataset.mswPanel);
            for(let el=field.parentElement;el&&el!==root;el=el.parentElement)if(el.tagName==='DETAILS')el.open=true;
            if(row){
                const all=root.querySelector('#mswitch-id-filter [data-filter-id="all"]');
                if(!row.getClientRects().length&&all&&!all.disabled)all.click();
                const editor=branchEditor(row);
                if(editor&&!editor.expanded&&!editor.button.disabled)editor.button.click();
                refreshActionCards();
            }
            syncAllDisclosures();paint();
            requestAnimationFrame(()=>requestAnimationFrame(()=>{
                if(!field.isConnected||!field.getClientRects().length){MSwitch_Dialog.notice('Feld ausgeblendet. '+f.where);return}
                field.focus({preventScroll:true});
                field.scrollIntoView({block:'center',behavior:'instant'});
            }));
        }
        function drawLinks(host,reader){
            host.replaceChildren();
            for(const f of findings){
                const b=document.createElement('button');b.type='button';
                b.title=texts?.diag_jump_field||'Zum betroffenen Feld';b.textContent=f.severity+' · '+f.where+' — '+f.message+' ↗';
                b.onclick=()=>go(f,reader);host.append(b);
            }
        }
        function bindLines(area,reader){
            if(!area)return;
            area.addEventListener('click',()=>{
                if(!findings.length||area.selectionStart!==area.selectionEnd)return;
                const line=area.value.slice(0,area.selectionStart).split('\n').pop()+area.value.slice(area.selectionStart).split('\n')[0];
                const matches=findings.filter(f=>line.includes(f.where)&&line.includes(f.code));
                if(matches.length===1)go(matches[0],reader);
            });
        }
        bindLines(logArea);
        function showFindings(data){
            if(!data)return;
            const version=data.runId+':'+(data.findingRevision||0);
            if(version===findingRun)return;
            findingRun=version;
            findings=data.findings||[];
            drawLinks(links);paint();
        }
        var scrollSession=null, logDrag=null;
        function logPoint(e) {
            if (!scrollSession || !modal.open || !logArea) return false;
            var l=logArea.getBoundingClientRect(), m=modal.getBoundingClientRect();
            var x=e.clientX,y=e.clientY;
            return x>=l.left && x<l.right && y>=l.top && y<l.bottom &&
                (x<m.left || x>=m.right || y<m.top || y>=m.bottom);
        }
        function moveLog(y) {
            logArea.scrollTop=y;
            if (followLog && scrollSession.follow) {
                followLog.checked=logArea.scrollHeight-logArea.clientHeight-logArea.scrollTop<=2;
            }
        }
        modal.addEventListener('wheel',function (e) {
            if (e.ctrlKey || !logPoint(e)) return;
            e.preventDefault();
            var unit=e.deltaMode===1?18:e.deltaMode===2?logArea.clientHeight:1;
            moveLog(logArea.scrollTop+e.deltaY*unit);
            logArea.scrollLeft+=e.deltaX*unit;
        },{passive:false});
        modal.addEventListener('pointerdown',function (e) {
            if (!logPoint(e) || e.button!==0 || !e.isPrimary) return;
            e.preventDefault();
            var r=logArea.getBoundingClientRect();
            var bar=e.pointerType==='mouse' && e.clientX>=r.right-Math.max(14,logArea.offsetWidth-logArea.clientWidth);
            logDrag={id:e.pointerId,y:e.clientY,top:logArea.scrollTop,
                factor:bar?logArea.scrollHeight/Math.max(1,logArea.clientHeight):-1};
            modal.setPointerCapture(e.pointerId);
        });
        modal.addEventListener('pointermove',function (e) {
            if (logDrag && logDrag.id===e.pointerId) moveLog(logDrag.top+(e.clientY-logDrag.y)*logDrag.factor);
        });
        ['pointerup','pointercancel','lostpointercapture'].forEach(function (type) {
            modal.addEventListener(type,function (e) {if (logDrag && logDrag.id===e.pointerId) logDrag=null;});
        });
        modal.addEventListener('keydown',function (e) {
            if (!scrollSession || !logArea || (e.key!=='PageUp' && e.key!=='PageDown')) return;
            e.preventDefault();
            moveLog(logArea.scrollTop+(e.key==='PageUp'?-1:1)*logArea.clientHeight*0.9);
        });
        function diagnosticLive(on) {
            if (logArea && logArea.dataset.mswLevel==='8') {
                logArea.dataset.mswDiagnostic=on?'1':'0';
                if(logArea.mswFilter)logArea.mswFilter.pause(on);
            }
            if (on && logArea && !scrollSession) scrollSession={follow:followLog && followLog.checked};
            if (!on && scrollSession) {
                if (followLog) followLog.checked=scrollSession.follow;
                scrollSession=null; logDrag=null;
            }
            if (liveBox) {
                if (on && !previousLive) {
                    previousLive={checked:liveBox.checked,disabled:liveBox.disabled};
                    liveBox.checked=true; liveBox.disabled=true;
                } else if (!on && previousLive) {
                    liveBox.checked=previousLive.checked; liveBox.disabled=previousLive.disabled; previousLive=null;
                }
            }
        }
        var poll = null, busy = false, report = null, runId = null, active = false;
        function t(de,en) { return german ? de : en; }
        function request(command) {
            var url = new URL(location.pathname,location.href);
            url.searchParams.set('cmd',command);
            url.searchParams.set('XHR','1');
            return window.MSwitchTransport.request(url.href,{credentials:'same-origin',cache:'no-store'}).then(function (res) {
                if (!res.ok) throw new Error('HTTP '+res.status);
                return res.json();
            });
        }
        // A read-only status check must never restart the idle period.
        var diagState=root.querySelector('[data-msw-extension="diag"]');
        var testState=root.querySelector('[data-msw-extension="test"]');
        if (diagState && testState) {
            var extPending=false, extTimer=null;
            mswAbort.signal.addEventListener('abort',function(){clearInterval(extTimer)});
            function updateExtensions() {
                if (extPending || !root.isConnected || document.hidden || !diagState.getClientRects().length) return;
                extPending=true;
                request('get '+device+' extensionStatus device').then(function (data) {
                    var labels=window.MSwitch_UI_Texts || {};
                    function render(el,v) {
                        el.textContent=v==='off' ? labels.ext_off || 'Not loaded' :
                            v==='active' ? labels.ext_active || 'Active' :
                            /^\d+$/.test(String(v)) ? (labels.ext_idle || 'Loaded')+' ('+v+' s)' : '–';
                    }
                    render(diagState,data.diag);
                    syncKnown(data.view);
                    render(testState,data.test);
                    if (!active && !busy && report && report.runId!==data.reportId && typeof data.reportId==='string') {
                        setReport(null);
                        updateRepairButton(0,false);
                        if(data.reportId) check();
                    }
                    var learning=data.learning||{};
                    var fallback={ready:'Ready for Level 8',inactive:'Single test unavailable',watch:'Waiting for events',observed:'Activity detected',setup:'Preparing',saved:'Saved',missing:'Not yet created',error:'Cannot read or invalid',runs:'tests for this device',enabled:'active rules'};
                    function word(k){return labels['learn_'+k]||fallback[k]||'–';}
                    root.querySelectorAll('[data-msw-learn]').forEach(function(el){
                        var k=el.dataset.mswLearn, item=learning[k]||{}, state=k==='mode'?learning.mode:item.status;
                        el.dataset.state=state||'';
                        el.textContent=word(state)+(state==='saved'?' · '+item.bytes+' B · '+(k==='Learning'?item.runs+' '+word('runs'):item.enabled+' '+word('enabled')):'');
                    });
                    root.querySelectorAll('[data-msw-field]').forEach(function(el){
                        var v=(data.fields||{})[el.dataset.mswField];
                        el.textContent=v==null||v===''?'–':v;
                    });
                }).catch(function () {diagState.textContent=testState.textContent='–';
                    root.querySelectorAll('[data-msw-learn],[data-msw-field]').forEach(function(el){el.textContent='–';el.dataset.state='';});})
                  .finally(function () {extPending=false;});
            }
            function trackExtensions() {
                if (extTimer) clearInterval(extTimer);
                if (!root.isConnected) return;
                updateExtensions();
                extTimer=setInterval(function () {
                    if (!root.isConnected) {clearInterval(extTimer); return;}
                    updateExtensions();
                },5000);
            }
            root.addEventListener('click',function (e) {
                if (e.target.closest('[data-msw-tab="diagnosis"],#msw-known')) setTimeout(updateExtensions,0);
            });
            mswListen(window,'pagehide',function () {clearInterval(extTimer);});
            mswListen(window,'pageshow',trackExtensions);
            mswListen(document,'visibilitychange',updateExtensions);
            trackExtensions();
        }
        function show(message) {
            active = true;
            if (!observing && status) status.textContent='';
            if(duration)duration.disabled=true;
            if(onlyScan)onlyScan.disabled=true;
            if(observing){
                if(status){status.removeAttribute('data-complete');status.textContent=message;if(runId && stop.parentNode!==status.parentNode)status.after(stop);}
                if(start)start.disabled=true;
                if(modal.open)modal.close();
                return;
            }
            if(supportUI?.active()){if(start)start.disabled=true;return}
            modalText.textContent = message;
            if (stop.parentNode && stop.parentNode!==controls)controls.append(stop);
            if (typeof modal.showModal === 'function') {if (!modal.open) modal.showModal();}
            else {modal.setAttribute('open','');}
            if (start) start.disabled = true;
        }
        function hide() {
            diagnosticLive(false);
            observing=false;
            if(onlyScan)onlyScan.disabled=false;
            if(duration)duration.disabled=!!onlyScan?.checked;
            if(stop.parentNode && stop.parentNode!==controls)controls.append(stop);
            active = false; pendingStop=null; controls.hidden=true;
            if (typeof modal.close === 'function' && modal.open) modal.close();
            else modal.removeAttribute('open');
            if (start) {
                start.disabled = false;

            }
        }
        modal.addEventListener('cancel',function (e) {e.preventDefault();});
        function schedule() {
            if (poll) clearTimeout(poll);
            if (root.isConnected) poll = setTimeout(check,1000);
        }
        var reportKey='MSwitch.diag8.viewed:'+location.pathname+':'+device;
        var attempted='', reportNotice='';
        try {attempted=sessionStorage.getItem(reportKey)||'';} catch(e) {}
        function reportVersion(data) {
            return data && data.runId && typeof data.report==='string' && data.report.trim()
                ? data.runId+':'+data.report.length : '';
        }
        function setReport(data) {
            report=data;
            var version=reportVersion(data);
            if(download) download.hidden=download.disabled=!version;
            reportNotice='';
            if(version && version!==attempted) {
                reportNotice=data.status==='done' ?
                    t('Diagnose abgeschlossen. Bericht verfügbar.','Diagnostic complete. Report available.') :
                    t('Diagnose abgebrochen. Teilbericht verfügbar.','Diagnostic aborted. Partial report available.');
            }
            if(status){status.textContent=reportNotice;status.toggleAttribute('data-complete',!!reportNotice && data.status==='done');}
        }
        let resetSeq=0,seenReset='';
        function clearLocal(data){
            if(!data || data.device!==device || !data.stamp || seenReset===data.stamp)return;
            seenReset=data.stamp;resetSeq++;
            setReport(null);updateRepairButton(0,false);
            document.querySelectorAll('dialog.msw-report-reader[open],dialog.msw-repair-dialog[open]').forEach(x=>x.close());
            if(logArea){logArea.mswBuffer?.clear();logArea.value='';}
        }
        mswListen(window,'mswBranchStored',e=>{
            if(e.detail!==device || active || (!report && !findings.length && knownButton?.hidden))return;
            const epoch=++resetSeq;
            request('get '+device+' diag8Status').then(d=>{
                if(epoch!==resetSeq || !root.isConnected || active || d.device!==device)return;
                syncKnown(d.view);
                if(d.status==='done'||d.status==='aborted'){
                    setReport(d);showFindings(d);
                    updateRepairButton(d.repair?.remaining||0,false);
                }else if(d.status==='idle'){
                    findings=[];findingRun='';links.replaceChildren();paint();
                    setReport(null);updateRepairButton(0,false);
                }
            }).catch(()=>{if(root.isConnected)check()});
        });
        mswListen(window,'mswLocalLogClear',e=>clearLocal(e.detail));
        const localClear=root.querySelector('[data-msw-clear-local]');
        if(localClear)localClear.onclick=async function(){
            if(active||busy)return;
            localClear.disabled=true;
            try{
                const result=await request('set '+device+' clearlog ui');
                if(!result.stamp || result.device!==device)throw Error();
                clearLocal(result);
            }catch(e){if(status)status.removeAttribute('data-complete');if(status)status.textContent='Löschen nicht bestätigt. Laufende Tests und Dateizugriff prüfen.';}
            finally{localClear.disabled=false}
        };
        mswListen(window,'mswReportsReset',function(e){
            if(seenReset===e.detail)return;
            seenReset=e.detail;resetSeq++;
            clearTimeout(poll);runId=null;
            setReport(null);updateRepairButton(0,false);
            findings=[];findingRun='';links.replaceChildren();paint();
            document.querySelectorAll('dialog.msw-report-reader[open],dialog.msw-repair-dialog[open]').forEach(x=>x.close());
            if(logArea){logArea.mswBuffer?.clear();logArea.value='';}
            if(knownButton)knownButton.hidden=true;
            request('get '+device+' diag8Status').then(d=>syncKnown(d.view)).catch(()=>{});
        });
        function apply(data) {
            if (!data || data.device !== device) throw new Error('invalid diagnostic response');
            supportUI?.update(data);
            if (data.status === 'running' || data.status === 'locked') {
                setReport(null);
                observing=data.phase==='observe';
                if(duration && data.duration)duration.value=data.duration;
                controls.hidden = data.status !== 'running' || !data.runId;
                runId = controls.hidden ? null : data.runId;
                diagnosticLive(!controls.hidden);
                updateRepairButton(controls.hidden ? 0 : data.repairCount, true);
                stop.disabled = !!pendingStop;
                show(+data.supportWaiting?t('Warte auf ersten Auslöser · Zeitmessung noch nicht gestartet','Waiting for first trigger · Timer not started'):observing?t('Laufzeitbeobachtung · Konfiguration gesperrt · Restzeit ','Observing · Configuration locked · Remaining ')+Math.ceil(Number(data.remaining)||0)+' s':t('Konfigurationsprüfung läuft','Checking configuration'));
                if (!observing && device==='MSwitch_Config' && data.batchRunId) {
                    var panel=document.getElementById('msw-all-debug');
                    if (panel && panel.attachAbort) panel.attachAbort(modal,data.batchRunId);
                }
                schedule();
            } else if (data.status === 'done' || data.status === 'aborted') {
                if (poll) clearTimeout(poll); poll=null;
                hide(); runId=null;
                syncKnown(data.view);
                setReport(data);showFindings(data);
                if (diagState && testState) updateExtensions();
                updateRepairButton(data.status === 'done' && data.repair && data.repair.remaining, false);
            } else if (data.status === 'idle') {
                setReport(null);
                updateRepairButton(0, false);
                if (poll) clearTimeout(poll); poll=null;
                hide(); runId=null;
            } else if (data.status === 'error') {
                setReport(null);
                updateRepairButton(0, false);
                runId=null; hide();
                if (status) status.textContent=data.error || t('Diagnose konnte nicht gestartet werden.','Unable to start diagnostic.');
            } else throw new Error('unknown state');
        }
        function ready() {
            busy=false;
            if (pendingStop && pendingStop.id===runId && active) finish(pendingStop.mode);
            else pendingStop=null;
        }
        function finish(mode='abort') {
            if (!runId || !active || controls.hidden) return false;
            stop.disabled=true;
            if (busy) { if(!pendingStop)pendingStop={id:runId,mode}; return true; }
            pendingStop=null; busy=true;
            if (poll) clearTimeout(poll);
            request('set '+device+' '+(mode==='complete'?'diag8SupportFinish':'diag8Stop')+' '+runId).then(apply).catch(function () {
                show(t('Abschluss wird geprüft …','Checking completion …')); schedule();
            }).finally(ready);
            return true;
        }
        stop.addEventListener('click',()=>{if(supportUI?.active())supportUI.complete();else finish()});
        function check() {
            if (busy || !root.isConnected) { if (active) schedule(); return; }
            busy=true;
            const epoch=resetSeq;
            request('get '+device+' diag8Status'+(runId?' '+runId:'')).then(d=>{if(epoch===resetSeq)apply(d)}).catch(function () {
                if (active) {supportUI?.disconnected();show(t('Verbindung unterbrochen. Diagnose-Status wird erneut abgefragt.','Connection lost. Checking diagnostic status again.'));schedule();}
            }).finally(ready);
        }
        let supportUI=null,supportInit=false;
        async function initSupport(){
            if(!start||device==='MSwitch_Config'||supportInit||supportUI||!root.isConnected)return;
            supportInit=true;
            try{
                const gate=await request('get MSwitch_Config developerAccess');
                if(+gate.supportAllowed!==1)return;
                const m=await import(FW_root+'/pgm2/MSwitch_Diagnose.js?v=20261230f');
                const info=await request('get '+device+' diag8Support info');
                if(+info.ok!==1||!root.isConnected)return;
                supportUI=m.mountSupport({root,start,device,request,stopTest:(expected,mode)=>{if(!expected || expected!==runId)return false;return finish(mode)},labels:info.labels,begin:async(seconds)=>{
                    if(!Number.isInteger(seconds)||seconds<100||seconds>3600||busy||active||!root.isConnected||dirtyGroups().length||window.MSwitch_Section_Conflict?.())return false;
                    busy=true;runId=null;setReport(null);supportUI.arm();
                    updateRepairButton(0,true);diagnosticLive(true);show(info.labels[34]);
                    try{const d=await request('set '+device+' diag8SupportStart '+seconds);apply(d);return true}
                    catch(e){supportUI?.disconnected();schedule();return true}
                    finally{ready()}
                }});
                if(supportUI)root.querySelector('[data-msw-support-locked]')?.remove();
            }catch(e){console.warn('MSwitch support',e)}
            finally{supportInit=false}
        }
        const supportLog=start?.closest('details');
        if(supportLog){
            mswListen(supportLog,'toggle',()=>{if(supportLog.open)initSupport()});
            if(supportLog.open&&supportLog.getClientRects().length)initSupport();
        }
        mswListen(root,'click',e=>{if(e.target.closest('[data-msw-tab="diagnosis"]'))initSupport()});
        if (start) start.addEventListener('click',async function () {
            if (busy || active) return;
            var staticOnly=!!onlyScan?.checked;
            if (!staticOnly && duration && !duration.reportValidity()) return;
            var requestedDuration=duration?duration.valueAsNumber:null;
            if (!(await MSwitch_Dialog.ask(staticOnly?onlyScan.dataset.ask:modal.getAttribute('data-confirm'),{titleKey:'dialog_diag_single',actionKey:'dialog_start'}))) return;
            if (busy || active || !root.isConnected || staticOnly!==!!onlyScan?.checked || (!staticOnly && duration && duration.valueAsNumber!==requestedDuration)) return;
            busy=true; setReport(null); runId=null;
            updateRepairButton(0, true);
            diagnosticLive(true);
            show(t('Diagnose wird gestartet …','Starting diagnostic …'));
            request('set '+device+' diag8Start'+(staticOnly?' scan':duration?' '+requestedDuration:'')).then(function(data){

                apply(data);
            }).catch(function () {
                show(t('Startstatus wird geprüft …','Checking start status …')); schedule();
            }).finally(ready);
        });
        // Bestaetigungsdialog: nur Vorschau, alle Werte als Text; kein HTML oder eval.
        var reviewingRepair=false;
        async function refreshTargetPanels(conflict){
            var url=new URL(location.pathname,location.href);url.searchParams.set('detail',device);
            var html=await window.MSwitchTransport.request(url.href,{cache:'no-store',credentials:'same-origin'}).then(r=>r.text());
            var fresh=new DOMParser().parseFromString(html,'text/html').getElementById('msw-modern-root');
            if(!fresh || fresh.dataset.mswDevice!==device || conflict())throw Error();
            for(var key of ['affected_first_devices','affected_second_devices','affected_third_devices']){
                var here=root.querySelector('#'+key),src=fresh.querySelector('#'+key);
                if(here && src)here.replaceChildren(...Array.from(src.options,o=>document.importNode(o,true)));
            }
            window.MSwitch_Modern_RefreshSavedPanels(fresh,'devices');
        }
        function targetConflict(){
            return !root.isConnected || active || busy || dirtyGroups().length ||
                (window.MSwitch_Section_Conflict && window.MSwitch_Section_Conflict());
        }
        root.addEventListener('click',async function(event){
            var button=event.target.closest('button[data-msw-target-check]');
            if(!button || reviewingRepair || button.disabled)return;
            var box=button.closest('.msw-missing'),notice=box.querySelector('[role=status]');
            var branch=button.dataset.mswTargetCheck;
            var base='set '+device+' mswTargetEditor '+branch+' ';
            var changed=false;
            var label=button.textContent;
            if(targetConflict()){notice.textContent='Bitte offene Änderungen zuerst speichern und laufende Tests beenden.';return;}
            button.disabled=true;reviewingRepair=true;
            notice.textContent='';button.textContent='Prüfe …';
            try {
                var data=await request(base+'options');
                if(!button.isConnected)return;
                if(data.status!=='options'||data.device!==device||data.fields[0]!==branch){
                    notice.textContent='Zweig nicht eindeutig oder Gerät inzwischen vorhanden. Bitte die Ansicht aktualisieren.';return;
                }
                var answer=await chooseTarget({branch:branch,id:data.fields[14]},data);
                if(!answer || !button.isConnected)return;
                if(targetConflict()){notice.textContent='Stand geändert. Bitte erneut prüfen.';return;}
                var command='remove '+data.removeProof;
                if(answer!=='remove'){
                    var target=data.choices.find(c=>answer==='replace '+c.name);
                    if(!target)throw Error();
                    command='replace '+target.proof+' '+target.name;
                }
                button.textContent='Speichere …';
                var result=await request(base+command);
                if(result.status!=='applied'||result.device!==device){
                    notice.textContent=result.status==='failed'?'Sicherung oder Änderung fehlgeschlagen. Gerätestand prüfen.':'Stand geändert oder Gerät gesperrt. Bitte erneut prüfen.';return;
                }
                changed=true;
                syncKnown(result.view);
                if(report && report.repair){report.repair=null;updateRepairButton(0,false);}
                await refreshTargetPanels(targetConflict);
                if(typeof MSwitch_UI_Feedback==='function')MSwitch_UI_Feedback('msw-target-feedback',answer==='remove'?'Zweig gelöscht und Konfiguration geprüft.':'Ziel ersetzt und Konfiguration geprüft.','success',6500);
            } catch(e) {
                notice.textContent=changed?'Gespeichert. Ansicht bitte aktualisieren.':'Stand konnte nicht bestätigt werden. Bitte Ansicht aktualisieren.';
                if(typeof MSwitch_UI_Feedback==='function')MSwitch_UI_Feedback('msw-target-feedback',notice.textContent,'warning',8000);
            } finally {reviewingRepair=false;button.disabled=changed;button.textContent=label;}
        });
        async function chooseTarget(plan,data) {
            if(!data)data=await request('set '+device+' diag8Apply '+(plan.token || report.runId)+' options');
            if(data.status!=='options'||data.device!==device)throw Error();
            var dialog=document.createElement('dialog');
            dialog.className='msw-repair-dialog msw-target-choice';
            function add(parent,tag,text,cls){
                var el=document.createElement(tag);el.textContent=text||'';
                if(cls)el.className=cls;parent.append(el);return el;
            }
            var head=add(dialog,'header','','msw-repair-head');
            add(head,'h3',data.choices.length?'Ersatzgerät wählen · '+data.choices.length:'Zielgerät fehlt');
            add(head,'strong',device+' · ID '+plan.id);
            var body=add(dialog,'div','','msw-repair-body');
            var fields=data.fields;
            var full=add(body,'details');
            add(full,'summary','Fehlendes Ziel und Befehlszweig anzeigen');
            var names=['Zweig','CMD1','CMD2','Argument 1','Argument 2','Verzögerung 1','Verzögerung 2','Zeit 1','Zeit 2','Bedingung 1','Bedingung 2','Wiederholungen','Intervall','Priorität','ID','Kommentar','Abbruch 1','Abbruch 2','Anzeige','Feld 19','Erneute Prüfung','Countdown 1','Countdown 2'];
            fields.forEach(function(value,j){add(full,'div',names[j]+' · '+(value||'–'));});
            if(data.refs.length)add(full,'p','Weitere Verweise bleiben unverändert · '+data.refs.join(', '));
            var selected=null,replace,previous,notice;
            function title(c){return (c.alias||'').trim()||c.name;}
            function used(c){return Number(c.used)===1;}
            function description(c){return (+c.preferred?'★ ':'')+(title(c)===c.name?'':c.name+' · ')+c.type;}
            if(data.choices.length){
                var choices=data.choices.slice().sort((a,b)=>(Number(b.preferred||0)-Number(a.preferred||0))||title(a).localeCompare(title(b),'de',{numeric:true,sensitivity:'base'}));
                var duplicates=new Map();
                choices.forEach(c=>duplicates.set(title(c).toLowerCase(),(duplicates.get(title(c).toLowerCase())||0)+1));
                var hints=choices.filter(c=>c.why);
                var search=add(body,'input','','msw-pick-search');
                search.type='search';search.placeholder='Name oder Geräte-ID suchen';
                search.setAttribute('aria-label',search.placeholder);search.autocomplete='off';
                var list=add(body,'div','','msw-pick-list');
                list.setAttribute('role','group');list.setAttribute('aria-label','Ersatzgerät');
                var entries=choices.map(function(c){
                    var row=add(list,'button','','msw-pick-row');
                    row.type='button';row.setAttribute('aria-pressed','false');
                    row.title=description(c);
                    var name=add(row,'span',title(c),'msw-pick-name');
                    if(used(c))add(row,'small','In Verwendung','msw-pick-used');
                    if(hints.length===1 && c.why)add(row,'small','Vorschlag','msw-pick-hint');
                    var meta=add(row,'small',description(c),'msw-pick-meta');
                    var duplicate=duplicates.get(title(c).toLowerCase())>1;
                    meta.hidden=!duplicate;
                    var entry={row:row,text:[c.alias,c.name,c.type].join(' ').toLowerCase(),reset:function(){
                        row.setAttribute('aria-pressed','false');meta.hidden=!duplicate;
                    }};
                    row.onclick=function(){
                        if(previous)previous.reset();
                        previous=entry;selected=c;row.setAttribute('aria-pressed','true');meta.hidden=false;
                        replace.disabled=false;
                        notice.textContent=used(c)?'Bereits Ziel in diesem Gerät. Doppelte Ausführung prüfen.':c.why||'';
                        row.scrollIntoView({block:'nearest'});
                    };
                    return entry;
                });
                var empty=add(list,'p','Kein Treffer. Suchbegriff ändern.');empty.hidden=true;
                search.oninput=function(){
                    var terms=search.value.toLowerCase().trim().split(/\s+/);
                    var count=0;
                    entries.forEach(function(entry){
                        entry.row.hidden=!terms.every(term=>entry.text.includes(term));
                        if(!entry.row.hidden)count++;
                    });
                    if(previous && previous.row.hidden){
                        previous.reset();previous=selected=null;replace.disabled=true;notice.textContent='';
                    }
                    empty.hidden=!!count;
                };
            }else add(body,'p','Kein passendes Ersatzgerät gefunden.');
            var remove=add(body,'button','Befehlszweig löschen …','msw-target-remove');
            remove.type='button';remove.onclick=()=>dialog.close('remove');
            var footer=add(dialog,'footer','','msw-repair-footer');
            function action(text,val,cls){
                var b=add(footer,'button',text,cls);b.type='button';b.onclick=()=>dialog.close(val);return b;
            }
            notice=add(footer,'small');notice.setAttribute('role','status');
            var cancel=action('Abbrechen','cancel');

            if(data.choices.length){replace=action('Gerät ersetzen','replace','msw-repair-apply');replace.disabled=true;}
            var op=await new Promise(function(resolve){
                dialog.onclose=function(){dialog.remove();resolve(dialog.returnValue);};
                root.append(dialog);dialog.showModal();cancel.focus();
            });
            if(op!=='remove' && !(op==='replace' && selected))return false;
            if(op==='replace'&&!selected.newBranch)throw Error();
            var question=op==='remove'?'Nur dieser Zweig wird gelöscht. Alle anderen Zweige und Geräte bleiben erhalten.':'Ziel durch '+title(selected)+' ('+description(selected)+') ersetzen? Befehle und Argumente bleiben erhalten.'+(used(selected)?' Dieses Ziel wird bereits verwendet. Doppelte Ausführung prüfen.':'');
            var deleting=op==='remove', actionName=deleting?'Zweig löschen':'Gerät ersetzen';
            const labels=window.MSwitch_UI_Texts.diag_group.split('~');
            const steps=window.MSwitch_UI_Texts.diag_steps.split('~');
            question=labels[7]+' · '+plan.branch+'\n'+labels[8]+' · '+(deleting?steps[48]:selected.newBranch)+'\n\n'+question;
            var ok=await MSwitch_Dialog.ask(question,{
                title:deleting?'Befehlszweig löschen?':'Zielgerät ersetzen?',action:actionName,tone:deleting?'danger':'warning',
                branchInfo:{device:device,id:plan.id,number:plan.branch.split('-AbsCmd').pop(),target:plan.branch.replace(/-AbsCmd[0-9]+$/,''),
                    commands:[fields[1]+' '+fields[3],fields[2]+' '+fields[4]]}
            });
            return ok && (op==='remove'?'remove':'replace '+selected.name);
        }
        if (fix) fix.addEventListener('click',async function () {
            if(active||busy||reviewingRepair||!report?.repair)return;
            const current=report,lang=window.MSwitch_UI_Texts||{};
            const cmd='set '+device+' diag8Choose '+current.runId+' ';
            let answer;
            reviewingRepair=true;
            try{
                if((root.getAttribute('data-msw-module-view')!=='1'&&dirtyGroups().length)||window.MSwitch_Section_Conflict?.()){status.textContent=lang.diag_unsaved;return}
                const first=current.repair;
                const menu=+first.remaining>1?(await request(cmd+'list')).menu:[first];
                if(!menu?.length)throw Error();
                menu.initial={plan:first};
                answer=await window.MSwitch_CompactFix(device,menu,async x=>{
                    if(current!==report||active||busy)throw Error();
                    const p=current.repair.pick===x.pick?current.repair:(await request(cmd+x.pick)).repair;
                    if(!p||current!==report)throw Error();
                    current.repair=p;
                    let data={};
                    if(['group','target'].includes(p.field)){
                        data=await request('set '+device+' diag8Apply '+(p.token||current.runId)+' options');
                        if(data.status!=='options'||data.device!==device)throw Error();
                        if(data.fields)data.commands=data.fields.slice(1,5);
                    }
                    return {...data,plan:p};
                },false);
                if(!answer)return;
                if(current!==report||answer.data.plan!==report.repair||active||busy)throw Error();
                if(answer.reject){const z=await request(cmd+'reject');if(z.status!=='rejected')throw Error();return}
            }catch(e){status.textContent=lang.diag_stale||'Check configuration';return}
            finally{reviewingRepair=false}
            var plan=report.repair;
            var fieldKind=plan.field || 'condition';
            var storage=fieldKind==='storage';
            var guided=fieldKind==='guided';
            var group=fieldKind==='group';
            var target=fieldKind==='target'||group;
            // Die Reparaturspalte ist serverseitig Teil der signierten Konfiguration.
            // CMD allein identifiziert das Feld nicht (z.B. Wiederholungsanzahl/-abstand).
            // Nach Bestätigung die gespeicherten Editoren abrufen, statt Rohwerte im DOM zu vergleichen.
            const refreshBranch = !storage && !group && (!guided || plan.editKey==='.Device_Affected_Details_new'||plan.editKey==='.Device_Affected');
            function conflict() {
                if(storage && typeof mswEventSaveBusy!=='undefined' && mswEventSaveBusy)return true;
                return !root.isConnected || (root.getAttribute('data-msw-module-view')!=='1' && dirtyGroups().length) || (window.MSwitch_Section_Conflict && window.MSwitch_Section_Conflict());
            }
            if (conflict()) {status.textContent=lang.diag_unsaved || 'Check unsaved changes.'; return;}
            var reviewedReport=report, accepted=answer.op;
            if (!accepted) return;
            // Nach dem asynchronen Dialog Zustand erneut pruefen; Servervalidierung bleibt zusaetzlich bestehen.
            if (!root.isConnected || active || busy || report!==reviewedReport || report.repair!==plan || conflict()) {
                status.textContent=lang.diag_stale || 'Check configuration and run level 8 again.'; return;
            }
            busy=true; fix.disabled=true;
            var nextRepair=null;
            request('set '+device+' diag8Apply '+(plan.token || report.runId)+(guided?' confirm '+plan.pick:target?' '+accepted:'')).then(async function (res) {
                if(res.status==='failed'){status.textContent='Sicherung oder Änderung fehlgeschlagen. Gerätestand prüfen.';return;}
                if (res.device!==device || res.status!=='applied') throw new Error('not confirmed');
                syncKnown(res.view);
                if (res.report) report.report=res.report;
                if (logArea && res.entry && !(logArea.value || '').includes(res.entry)) {
                    if(logArea.mswBuffer) logArea.mswBuffer.append(res.entry);
                    else logArea.value=(logArea.value+'\n\n'+res.entry+'\n').slice(-131072);
                    if (followLog && followLog.checked) logArea.scrollTop=logArea.scrollHeight;
                }
                if(storage){
                    if(typeof MSwitch_LiveEventInvalidate==='function')MSwitch_LiveEventInvalidate();
                    if(typeof MSwitch_EventSave_Sync==='function')MSwitch_EventSave_Sync('off');
                }
                if(res.rechecked && Array.isArray(res.findings)){findings=res.findings;report.findings=findings}
                drawLinks(links);paint();
                nextRepair=res.repair || null;
                status.textContent=nextRepair ? (lang.diag_more || 'Saved. Further corrections available')+' ('+nextRepair.remaining+')' :
                    lang.diag_saved || 'Saved. Run level 8 again.';
                if(!res.rechecked)status.textContent=lang.diag_recheck_failed||'Saved. Recheck failed.';
                if(guided&&res.updatedField){
                    const match=/^\.Trigger_time_([1-5])$/.exec(plan.editKey);
                    const input=match?root.querySelector('#'+['','timeon','timeoff','timeononly','timeoffonly','timeonoffonly'][Number(match[1])]):null;
                    if(input)input.value=res.updatedField.replaceAll('#[dp]',':').replaceAll('[NEXTTIMER]','␔');
                }
                if(group||guided)status.textContent+=' '+(lang.diag_group||'').split('~')[13];
                if(refreshBranch && root.getAttribute('data-msw-module-view')!=='1'){
                    try {
                        if(conflict())throw Error();
                        if(fieldKind==='timer'){
                            const timerField=root.querySelector('#'+['','timeon','timeoff','timeononly','timeoffonly','timeonoffonly'][Number(plan.branch.slice(-1))]);
                            if(timerField)timerField.value=plan.after.replaceAll('#[dp]',':').replaceAll('[NEXTTIMER]','␔');
                            if(window.MSwitch_Modern_DirtySaved)window.MSwitch_Modern_DirtySaved(['trigger-0']);
                        }else await refreshTargetPanels(conflict);
                        paint();
                    }catch(e){status.textContent=lang.diag_refresh_failed||'Saved. Refresh view.';return;}
                }
                if (typeof MSwitch_UI_Feedback==='function') MSwitch_UI_Feedback('msw-diag-repair-feedback',status.textContent,res.rechecked?'success':'warning',8000);
            }).catch(function () {
                status.textContent=lang.diag_stale || 'Check configuration and run level 8 again.';
            }).finally(function () {if(report)report.repair=nextRepair;updateRepairButton(nextRepair && nextRepair.remaining, false);busy=false;});
        });
        if (download) download.addEventListener('click',function () {
            var version=reportVersion(report);
            if (!version || active || busy) return;
            var labels=window.MSwitch_UI_Texts||{};
            var panel=document.createElement('dialog');
            panel.className='msw-report-reader';
            function element(tag,text) {
                var el=document.createElement(tag);
                if(text)el.textContent=text;
                panel.appendChild(el);
                return el;
            }
            function button(text,action) {
                var btn=element('button',text);
                btn.type='button';
                btn.addEventListener('click',action);
                return btn;
            }
            var title=element('strong',device+' · Level 8');
            panel.setAttribute('aria-label',title.textContent);
            var close=button(labels.report_close||t('Schließen','Close'),function(){panel.close();});
            const reportLinks=element('div');reportLinks.className='msw-finding-links';
            drawLinks(reportLinks,panel);
            var field=element('textarea');bindLines(field,panel);
            field.readOnly=true;
            field.value=window.MSwitchTransport.scrub(report.report);
            field.setAttribute('aria-label',title.textContent);
            var note=element('div');
            note.setAttribute('role','status');
            function manualCopy(){
                field.focus();field.select();field.setSelectionRange(0,field.value.length);
                var ok=false;
                try {ok=document.execCommand('copy');}catch(e){}
                note.textContent=ok?copied:(labels.report_manual||t('Text markiert. Im Textmenü „Kopieren“ wählen.','Select Copy in the text menu.'));
            }
            var copied=labels.report_copied||t('Bericht kopiert.','Report copied.');
            button(labels.report_copy||t('Text kopieren','Copy text'),function(){
                if(navigator.clipboard && navigator.clipboard.writeText){
                    navigator.clipboard.writeText(field.value).then(function(){note.textContent=copied;},manualCopy);
                }else manualCopy();
            });
            button(labels.report_print||t('Drucken / PDF','Print / PDF'),function(){
                var frame=document.createElement('iframe');
                frame.style.cssText='position:fixed;left:-10000px;top:0;width:800px;height:600px;border:0';
                frame.title=title.textContent;
                panel.appendChild(frame);
                try {
                    var doc=frame.contentDocument;
                    doc.title=title.textContent;
                    var pre=doc.createElement('pre');
                    pre.style.cssText='white-space:pre-wrap;overflow-wrap:anywhere;font:10pt monospace';
                    pre.textContent=title.textContent+'\n\n'+field.value;
                    doc.body.appendChild(pre);
                    frame.contentWindow.addEventListener('afterprint',function(){frame.remove();},{once:true});
                    frame.contentWindow.print();
                }catch(e){frame.remove();note.textContent=t('Drucken nicht verfügbar. Bitte Text kopieren.','Printing unavailable. Copy the text instead.');}
            });
            if(typeof mswReportStrings!=='undefined' && field.value.trim()){
                const flowText=mswReportStrings.flow.split('~');
                let viewerAllowed=false;
                const openViewer=button(flowText[0],async function(){
                    if(!viewerAllowed)return;
                    openViewer.disabled=true;
                    note.textContent='';
                    try{
                        const viewer=await import(FW_root+'/pgm2/MSwitch_Diagnose.js?v=20261230f');
                        await viewer.openReport(field.value,mswReportStrings,()=>panel.open);
                    }catch(e){
                        if(e.message==='developer-access'){setViewerAccess(false);note.textContent=mswReportStrings.locked;}
                        else note.textContent=flowText[79];
                    }
                    finally{openViewer.disabled=!viewerAllowed;}
                });
                function setViewerAccess(allowed){
                    viewerAllowed=!!allowed;
                    openViewer.disabled=!viewerAllowed;
                    openViewer.title=window.MSwitchRestricted?.viewer?mswReportStrings.restriction:'';
                    openViewer.style.cssText=viewerAllowed?'background:#196240;color:white;border-color:#196240;font-weight:600':'opacity:.6;cursor:not-allowed;font-weight:600';
                }
                const viewerMark=document.createElement('span');
                viewerMark.className='msw-restriction-icon';
                viewerMark.textContent='ⓘ';viewerMark.title=mswReportStrings.restriction;
                viewerMark.tabIndex=0;viewerMark.setAttribute('role','img');viewerMark.setAttribute('aria-label',mswReportStrings.restriction);
                if(window.MSwitchRestricted?.viewer)openViewer.after(viewerMark); // MSW_RELEASE_TEMP
                setViewerAccess(false);
                import(FW_root+'/pgm2/MSwitch_Diagnose.js?v=20261230f').then(m=>m.featureAccess()).then(g=>{
                    setViewerAccess(+g?.allowed===1);
                }).catch(()=>setViewerAccess(false));
            }
            if(window.isSecureContext)button(labels.report_file||t('Als Datei speichern','Save file'),function(){
                var url=URL.createObjectURL(new Blob([field.value],{type:'text/plain;charset=utf-8'}));
                var link=document.createElement('a');
                link.href=url;
                link.download='MSwitch-Debug8-'+device.replace(/[^A-Za-z0-9_.-]/g,'_')+'-'+version.split(':')[0]+'.log';
                panel.appendChild(link);link.click();link.remove();
                setTimeout(function(){URL.revokeObjectURL(url);},30000);
            });
            panel.addEventListener('close',function(){panel.remove();},{once:true});
            document.body.appendChild(panel);
            panel.showModal();
            close.focus();
            attempted=version;
            try {sessionStorage.setItem(reportKey,version);} catch(e) {}
            if(status && status.textContent===reportNotice) status.textContent='';
            reportNotice='';
        });
        mswExports.mswitchDiag8Lock=window.mswitchDiag8Lock=function () { if (!busy) check(); else schedule(); };
        // One status request when a diagnostic button is present, also recovers the last report.
        if (start || device==='MSwitch_Config') check();
        mswListen(window,'pagehide',function () {if(poll) clearTimeout(poll);});
    }());

    // MSW_RUNTIME_TILES_JS BEGIN
    var runtimeTiles = root.querySelector('.msw-modern-stats');
    {
        var safeButton = root.querySelector('#msw-header-safemode');
        var safeError = root.querySelector('#msw-safemode-error');
        var safeGerman = root.getAttribute('data-language') === 'de';
        function safeText(key,en,de) {return runtimeText(key,safeGerman ? de : en);}
        var safeSnapshot = null, safeTimer = null, safeBusy = false, safeDeadline = 0;
        var safeOverview = function () {
            if (!safeSnapshot || safeSnapshot.safeStage === '1' || !safeSnapshot.deviceState ||
                safeSnapshot.deviceState === 'disabled(safemode)') return;
            var device = root.getAttribute('data-msw-device');
            // Native Widget-Struktur und informid nicht ersetzen, nur den exakten alten Status.
            var nodes = Array.from(document.querySelectorAll('[informid]')).filter(function(el) {
                var id = el.getAttribute('informid');
                return id === device || id === device+'-state';
            }).concat(Array.from(root.querySelectorAll('.msw-native-overview-row')));
            nodes.forEach(function(el) {
                var walker = document.createTreeWalker(el,NodeFilter.SHOW_TEXT);
                for (var n=walker.nextNode(); n; n=walker.nextNode()) {
                    if (n.nodeValue.trim() === 'disabled(safemode)') n.nodeValue = safeSnapshot.deviceState;
                }
            });
        };
        function safeTick() {
            if (safeTimer !== null) clearTimeout(safeTimer);
            safeTimer = null;
            if (!safeSnapshot || !safeButton || !root.isConnected) return;
            var stage = safeSnapshot.safeStage;
            var seconds = stage === '2' ? Math.max(0,Math.ceil((safeDeadline-performance.now())/1000)) : 0;
            safeButton.hidden = stage === '0' || (stage === '2' && seconds === 0);
            safeButton.setAttribute('data-stage',stage);
            safeButton.querySelector('[data-safe-heading]').textContent = stage === '2' ?
                safeText('safemode_2','Safemode 2 - temporarily blocked','Safemode 2 - Device vorübergehend gesperrt') : safeText('safemode_1','Safemode 1 - device disabled','Safemode 1 - Device deaktiviert');
            var countdown = safeButton.querySelector('[data-safe-countdown]');
            countdown.hidden = stage !== '2';
            countdown.textContent = safeText('safemode_remaining','Automatic release in {seconds} s','Automatische Freigabe in {seconds} s').replace('{seconds}',seconds);
            if (stage === '2' && seconds > 0) safeTimer = setTimeout(safeTick,Math.min(1000,Math.max(1,safeDeadline-performance.now())));
        }
        function safeUpdate(data) {
            if (!safeButton || typeof data.safeStage !== 'string') return;
            safeSnapshot = data;
            safeDeadline = performance.now() + Math.max(0,(Number(data.safeUntil)-Number(data.stamp))*1000);
            var disabled = root.querySelector('.msw-header-disabled');
            if (disabled) disabled.hidden = data.disabled !== '1' || data.safeStage === '1';
            safeTick();
            safeOverview();
        }
        if (safeButton) safeButton.addEventListener('click',async function () {
            if (safeBusy || safeButton.hidden || !safeSnapshot) return;
            var reviewedStage=safeSnapshot.safeStage, reviewedToken=safeSnapshot.safeToken;
            if (!(await MSwitch_Dialog.ask(safeText('safemode_confirm','Reset protection? Correct the cause first.','Safemode zurücksetzen? Bitte zuerst die Ursache beheben.'),{titleKey:'dialog_safemode',actionKey:'dialog_apply',tone:'danger'}))) return;
            if (safeBusy || safeButton.hidden || !safeSnapshot || !root.isConnected || safeSnapshot.safeStage!==reviewedStage || safeSnapshot.safeToken!==reviewedToken) return;
            safeBusy = true; safeButton.disabled = true; safeError.hidden = true;
            var url = new URL(location.pathname,location.href);
            url.searchParams.set('cmd','set '+root.getAttribute('data-msw-device')+' safemodeReset '+safeSnapshot.safeStage+' '+safeSnapshot.safeToken);
            url.searchParams.set('XHR','1');
            window.MSwitchTransport.request(url.href,{credentials:'same-origin',cache:'no-store'}).then(function(response) {
                if (!response.ok) throw new Error('HTTP '+response.status);
                return response.json();
            }).then(function(data) {
                if (!data || data.error || data.device !== root.getAttribute('data-msw-device')) throw new Error('reset');
                window.MSwitch_RuntimeTiles_Update(data);
            }).catch(function() {
                safeError.textContent = safeText('safemode_error','Reset failed or protection changed. Check the current state.','Rücksetzung fehlgeschlagen oder Schutzstatus geändert. Bitte aktuellen Status prüfen.');
                safeError.hidden = false;
                runtimeRefresh();
            }).finally(function() {safeBusy = false; safeButton.disabled = false;});
        });
        var runtimeStamp = 0, runtimePending = false;
        function runtimeText(key,fallback) {
            var value = texts[key];
            return value && value !== '['+key+']' ? value : fallback;
        }
        function runtimeTime(at) {
            var date = new Date(Number(at)*1000), now = new Date();
            var locale = root.getAttribute('data-language') || undefined;
            var time = date.toLocaleTimeString(locale,{hour:'2-digit',minute:'2-digit',second:'2-digit'});
            var day = date.toDateString() === now.toDateString() ?
                runtimeText('runtime_today','Today') : date.toLocaleDateString(locale,{day:'2-digit',month:'2-digit',year:'numeric'});
            return day+', '+time;
        }
        function runtimeDetail(cmd,id,source) {
            var parts = [];
            if (cmd === 'both') parts.push('CMD1 + CMD2');
            else if (cmd === '1' || cmd === '2') parts.push('CMD'+cmd);
            if (id !== '' && id != null) parts.push('ID '+id);
            var fallback = {set:'Set command',event:'Event trigger',timer:'Time trigger',delay:'Delay',repeat:'Repeat'};
            if (fallback[source]) parts.push(runtimeText('runtime_source_'+source,fallback[source]));
            return parts.join(' · ');
        }
        mswExports.MSwitch_RuntimeTiles_Update=window.MSwitch_RuntimeTiles_Update= function (data) {
            if (!data || data.device !== root.getAttribute('data-msw-device') || !root.isConnected ||
                !Number.isFinite(Number(data.stamp)) || Number(data.stamp) < runtimeStamp) return;
            runtimeStamp = Number(data.stamp);
            safeUpdate(data);
            if (!runtimeTiles) return;
            ['last','next'].forEach(function (kind) {
                var value = runtimeTiles.querySelector('[data-msw-runtime-value="'+kind+'"]');
                var detail = runtimeTiles.querySelector('[data-msw-runtime-detail="'+kind+'"]');
                var at = Number(data[kind+'At']);
                if (at > 0) {
                    value.textContent = runtimeTime(at);
                    detail.textContent = runtimeDetail(data[kind+'Cmd'],data[kind+'Id'],data[kind+'Source']) || '\u00a0';
                } else {
                    value.textContent = kind === 'last' ? runtimeText('runtime_no_last','Not yet recorded') :
                        data.disabled === '1' ? runtimeText('runtime_disabled','Disabled') : runtimeText('runtime_no_next','No scheduled action');
                    detail.textContent = '\u00a0';
                }
                detail.hidden=!detail.textContent.trim();
            });
        };
        try {window.MSwitch_RuntimeTiles_Update(JSON.parse(root.getAttribute('data-msw-runtime')));} catch (e) {}
        // Kein Polling: einmalige Synchronisation beim Laden, nach Rueckkehr zum
        // Tab oder Netz-Wiederverbindung. Weitere Aenderungen kommen per Longpoll.
        function runtimeRefresh() {
            if (runtimePending || !root.isConnected || document.hidden) return;
            runtimePending = true;
            var url = new URL(location.pathname,location.href);
            url.searchParams.set('cmd','get '+root.getAttribute('data-msw-device')+' uiRuntimeTiles');
            url.searchParams.set('XHR','1');
            window.MSwitchTransport.request(url.href,{credentials:'same-origin',cache:'no-store'}).then(function (response) {
                if (!response.ok) throw new Error('HTTP '+response.status);
                return response.json();
            }).then(window.MSwitch_RuntimeTiles_Update).catch(function () {}).finally(function () {runtimePending = false;});
        }
        mswListen(window,'load',runtimeRefresh,{once:true});
        mswListen(window,'online',runtimeRefresh);
        mswListen(document,'visibilitychange',function () {if (!document.hidden) runtimeRefresh();});
    }
    // MSW_RUNTIME_TILES_JS END
    var debugDetails = root.querySelector('.msw-modern-debug-details');
    if (debugDetails) {
        debugDetails.addEventListener('toggle', function () {
            if (!debugDetails.open) return;
            var scroll = debugDetails.querySelector('#autoscroll');
            var log = debugDetails.querySelector('textarea[id="log"]');
            if (scroll && scroll.checked && log) log.scrollTop = log.scrollHeight;
        });
    }
    function applyFhemTheme() {
        if (!window.getComputedStyle || !root.parentElement || !root.style) return;
        function style(el) { return el ? window.getComputedStyle(el) : null; }
        function rgba(value) {
            var match = String(value || '').trim().match(/^rgba?\(\s*([\d.]+%?)[,\s]+([\d.]+%?)[,\s]+([\d.]+%?)(?:\s*[,/]\s*([\d.]+%?))?\s*\)$/i);
            if (!match) return null;
            function channel(v) { return Math.max(0,Math.min(255,parseFloat(v)*(v.endsWith('%')?2.55:1))); }
            var alpha = match[4] === undefined ? 1 : Math.max(0,Math.min(1,parseFloat(match[4])*(match[4].endsWith('%')?.01:1)));
            return [channel(match[1]),channel(match[2]),channel(match[3]),alpha];
        }
        function mix(from,to,amount) {
            return [0,1,2].map(function (i) { return from[i]*(1-amount)+to[i]*amount; });
        }
        function rgb(value) { return 'rgb('+value.map(function (v) { return Math.round(v); }).join(', ')+')'; }
        function luminance(value) {
            var c = value.map(function (v) { v=v/255; return v<=.04045?v/12.92:Math.pow((v+.055)/1.055,2.4); });
            return .2126*c[0]+.7152*c[1]+.0722*c[2];
        }
        function contrast(a,b) { var x=luminance(a), y=luminance(b); return (Math.max(x,y)+.05)/(Math.min(x,y)+.05); }
        function readable(value,bg,toward) {
            for (var step=0;step<=10;step++) {
                var candidate=mix(value,toward,step/10);
                if (contrast(candidate,bg)>=4.5) return candidate;
            }
            return contrast([0,0,0],bg)>=contrast([255,255,255],bg)?[0,0,0]:[255,255,255];
        }
        // Transparente und halbtransparente FHEM-Flaechen auf den
        // tatsaechlichen Hintergrund des Elternbaumes verrechnen.
        var parentStyle=style(root.parentElement);
        var parentInk=rgba(parentStyle && parentStyle.color);
        var fallback=parentInk && luminance(parentInk.slice(0,3))>.5?[20,20,20]:[255,255,255];
        function effectiveBackground(el) {
            var layers=[];
            for (var node=el;node;node=node.parentElement) {
                var cs=style(node), layer=rgba(cs && cs.backgroundColor);
                // Vollstaendig transparente Farben ueberspringen.
                if (layer && layer[3]>0) {
                    layers.push(layer);
                    if (layer[3]>=1) break;
                }
            }
            var out=fallback.slice();
            for (var i=layers.length-1;i>=0;i--) out=mix(out,layers[i],layers[i][3]);
            return out;
        }
        var page=effectiveBackground(root.parentElement);
        var preferredInk=parentInk ? parentInk.slice(0,3) : (luminance(page)>.45?[0,0,0]:[255,255,255]);
        var ink=readable(preferredInk,page,preferredInk);
        // FHEM-eigene Tabellen ausserhalb des neuen Blocks verwenden;
        // die eigenen CSS-Variablen duerfen NICHT zur Farbquelle werden.
        var content=root.closest('#content') || document.body || document.documentElement;
        function outside(el) { return !root.contains(el) && !el.contains(root); }
        // MSW_THEME_STABLE_SAMPLE: feste native FHEM-Referenz, unabhaengig von sichtbaren Tabellen.
        var probe=document.createElement('table');
        probe.className='block';
        probe.setAttribute('aria-hidden','true');
        probe.style.cssText='position:absolute;visibility:hidden;pointer-events:none;width:1px;height:1px;overflow:hidden';
        var probeRow=probe.insertRow();
        probeRow.className='even';
        var probeCell=probeRow.insertCell();
        var sample=page;
        try {
            content.appendChild(probe);
            sample=effectiveBackground(probeCell);
        } finally { if (probe.parentNode) probe.parentNode.removeChild(probe); }
        var card=mix(page,sample,.65);
        // Auch bei monochromen Styles eine dezente Abgrenzung beibehalten.
        var minimumCard=mix(page,ink,.06);
        if (Math.abs(luminance(page)-luminance(card))<Math.abs(luminance(page)-luminance(minimumCard))) card=minimumCard;
        ink=readable(ink,card,ink);
        // Die native Akzentfarbe muss unabhaengig vom mobilen Klappzustand
        // bleiben. Keine Farben aus unseren bereits gestalteten Karten lesen.
        // Ein neutraler Textlink darf eine vorhandene native Akzentfarbe
        // nicht verdraengen (z.B. schwarzer Link, gruene FHEM-Selects).
        function nativeAccent() {
            function isNative(el) {
                return outside(el) && !el.closest('.msw-native-command-card,.msw-native-settings-toggle,.msw-help-toolbar-modern');
            }
            function chromatic(c) {
                return c && c[3]>.05 && Math.max(c[0],c[1],c[2])-Math.min(c[0],c[1],c[2])>=12;
            }
            function getColor(el) {
                var cs=style(el);
                return rgba(cs && cs.color);
            }
            var candidates=[], nativeSelectors=['table.block a[href]','a[href]','select'];
            nativeSelectors.forEach(function (selector) {
                Array.from(content.querySelectorAll(selector)).filter(isNative).forEach(function (el) {
                    var c=getColor(el);
                    if (c && c[3]>.05) candidates.push(c);
                });
            });
            // FHEMWEB kann die einzigen nativen Controls in das Modul
            // verschieben. Die unsichtbare, kurzlebige Probe erhaelt den
            // echten FHEM-Style ausserhalb aller MSwitch-CSS-Karten.
            var probe=document.createElement('span');
            probe.style.cssText='position:absolute!important;visibility:hidden!important;pointer-events:none!important;left:0;top:0;width:0;height:0;overflow:hidden;';
            probe.setAttribute('aria-hidden','true');
            try {
                var a=document.createElement('a');
                a.setAttribute('href','#msw-native-accent-probe');
                a.textContent='x';
                a.tabIndex=-1;
                var select=document.createElement('select');
                select.tabIndex=-1;
                var option=document.createElement('option');
                option.textContent='x';
                select.appendChild(option);
                probe.appendChild(a);probe.appendChild(select);
                content.appendChild(probe);
                [a,select].forEach(function(el) {
                    var c=getColor(el);
                    if (c && c[3]>.05) candidates.push(c);
                });
            } finally { if (probe.parentNode) probe.remove(); }
            return candidates.find(chromatic) || candidates[0] || null;
        }
        var linkColor=nativeAccent();
        var accent=readable(linkColor ? linkColor.slice(0,3) : ink,card,ink);
        var soft=mix(card,accent,.13);
        accent=readable(accent,soft,ink);
        var muted=readable(mix(ink,card,.30),card,ink);
        var palette={
            '--msw-bg':page, '--msw-card':card, '--msw-ink':ink,
            '--msw-muted':muted, '--msw-border':mix(card,ink,.27),
            '--msw-accent':accent, '--msw-soft':soft
        };
        Object.keys(palette).forEach(function (key) { root.style.setProperty(key,rgb(palette[key])); });
        // Auch bereits versetzte mobile FHEM-Bloecke synchronisieren.
        Array.from(content.querySelectorAll('.msw-help-toolbar-modern,.msw-native-command-card,.msw-native-settings-panel,.msw-native-settings-toggle')).forEach(function (block) {
            Object.keys(palette).forEach(function (key) {
                block.style.setProperty(key,rgb(palette[key]));
            });
        });
    }

    var themePending=false;
    function scheduleFhemTheme() {
        if (themePending) return;
        themePending=true;
        var next=window.requestAnimationFrame || function (fn) { return window.setTimeout(fn,0); };
        next.call(window,function () { themePending=false; applyFhemTheme(); });
    }
    // Normaler FHEM-Stylewechsel laedt die Seite neu. Auch dynamisch
    // geladene / gewechselte Stylesheets und Theme-Klassen werden erfasst.
    applyFhemTheme();
    if (window.addEventListener) mswListen(window,'load',scheduleFhemTheme);
    if (document.addEventListener) mswListen(document,'load',function (event) {
        if (event.target && event.target.tagName === 'LINK') scheduleFhemTheme();
    },true);
    if (typeof MutationObserver !== 'undefined' && document.head) {
        var themeObserver=new MutationObserver(scheduleFhemTheme);
        themeObserver.observe(document.head,{childList:true,subtree:true,attributes:true,attributeFilter:['href','disabled','media','class','style']});
        if (document.documentElement) themeObserver.observe(document.documentElement,{attributes:true,attributeFilter:['class','style','data-theme','data-bs-theme']});
        if (document.body) themeObserver.observe(document.body,{attributes:true,attributeFilter:['class','style','data-theme','data-bs-theme']});
    }
    (function integrateNativeDeviceOverview() {
        if (root.getAttribute('data-msw-native-overview') !== '1') return;
        var device = root.getAttribute('data-msw-device');
        var content = root.closest('#content');
        if (!device || !content) return;
        // Ausschliesslich die Detailseite des eigenen Devices, nie Raumlisten.
        try {
            if (new URL(window.location.href).searchParams.get('detail') !== device) return;
        } catch (ignore) { return; }
        var integrated = false, stopped = false;
        function beforeRoot(node) {
            return node && content.contains(node) && !root.contains(node) &&
                !node.contains(root) && !!(node.compareDocumentPosition(root) & 4);
        }
        function normalized(value) {
            return String(value || '').trim().replace(/\s+/g,'').toLowerCase();
        }
        function namedOverview(node) {
            return ['id','name','data-name','data-group','group'].some(function (name) {
                return normalized(node.getAttribute(name)) === 'deviceoverview';
            });
        }
        function heading(node) {
            return node && normalized(node.textContent) === 'deviceoverview' &&
                !node.querySelector('input,select,textarea,[informid]');
        }
        function isDevice(node) {
            var elements = [node].concat(Array.from(node.querySelectorAll('[informid],[id],[dev],[data-device],[data-name],a[href]')));
            return elements.some(function (el) {
                var inform = el.getAttribute('informid');
                if (inform === device || inform === device+'-state') return true;
                if (['id','dev','data-device','data-name'].some(function (attr) {
                    return el.getAttribute(attr) === device;
                })) return true;
                if (!el.matches('a[href]')) return false;
                try {
                    var url = new URL(el.getAttribute('href'),window.location.href);
                    return url.origin === window.location.origin &&
                        url.searchParams.get('detail') === device;
                } catch (ignore) { return false; }
            });
        }
        function outsideTableText(node, table) {
            if (node === table) return '';
            if (node.nodeType === 3) return node.nodeValue || '';
            if (node.nodeType !== 1 || node.matches('script,style')) return '';
            return Array.from(node.childNodes).map(function (child) {
                return outsideTableText(child,table);
            }).join(' ');
        }
        function safeBlock(node, table) {
            if (!beforeRoot(node) || !node.matches('div,section,table')) return false;
            // Keine anderen Tabellen/Formulare oder Bedienelemente mitnehmen.
            if (Array.from(node.querySelectorAll('table')).some(function (nested) {
                return nested !== table && !table.contains(nested);
            })) return false;
            if (Array.from(node.querySelectorAll('form,input,select,textarea,button,[informid]')).some(function (el) {
                return !table.contains(el);
            })) return false;
            var outside = normalized(outsideTableText(node,table));
            return outside === '' || outside === 'deviceoverview';
        }
        function locateOverview() {
            var matches = [];
            Array.from(content.querySelectorAll('table')).filter(beforeRoot).forEach(function (table) {
                var rows = Array.from(table.rows || []);
                var deviceRows = rows.filter(isDevice);
                if (deviceRows.length !== 1) return;
                var row = deviceRows[0];
                // Die DeviceOverview ist die einzelne Geraetezeile. Ein separater
                // Titel-/Leer-TR ist erlaubt, eine mehrzeilige Raumliste nicht.
                if (rows.some(function (other) {
                    return other !== row && normalized(other.textContent) !== '' && !heading(other);
                })) return;
                var found = null, recognized = false;
                for (var block=table; safeBlock(block,table); block=block.parentElement) {
                    if (namedOverview(block) ||
                        normalized(outsideTableText(block,table)) === 'deviceoverview' ||
                        rows.some(function (r) { return r !== row && heading(r); }) ||
                        (table.caption && heading(table.caption))) recognized = true;
                    // Groessten eindeutig zugehoerigen Container behalten:
                    // z.B. makeTable und ggf. dessen roomoverview-Wrapper.
                    if (recognized) found = {nodes:[block],table:table,row:row};
                }
                // Manche FHEMWEB-Versionen benutzen eine separate Ueberschrift
                // direkt vor der Tabelle/ihrem Wrapper.
                if (!found) {
                    for (var group=table; safeBlock(group,table); group=group.parentElement) {
                        var title = group.previousElementSibling;
                        if (beforeRoot(title) && heading(title) && title.matches('div,span,h1,h2,h3,h4,label,p')) {
                            found = {nodes:[title,group],table:table,row:row};
                        }
                    }
                }
                if (found) matches.push(found);
            });
            // Im Zweifel nichts verschieben; kein generischer Tabellen-Umbau.
            return matches.length === 1 ? matches[0] : null;
        }
        function tryMove() {
            if (integrated || stopped || !root.isConnected) return;
            var header = root.querySelector('.msw-modern-header');
            if (!header || header.parentElement !== root) return;
            var candidate = locateOverview();
            if (!candidate) return;
            var nodes = candidate.nodes, table = candidate.table, row = candidate.row;
            // Respektiere FHEMWEB deviceOverview=never bzw. verdeckte Zeilen.
            if (!table.getClientRects().length || !row.getClientRects().length) return;
            var dock = document.createElement('div');
            dock.className = 'msw-modern-native-overview';
            dock.setAttribute('role','group');
            dock.setAttribute('aria-label',texts.device_controls);
            var positions = [], marks = [], translated = [], nativeSliderStyles = [], sliderStyleChanges = [];
            // FHEMWEB hat die Original-Widgets zu diesem Zeitpunkt bereits aufgebaut.
            // Vor dem Verschieben nur die relevanten, eventuell geerbten Angaben
            // erfassen. Keine Breite, Griffposition, Farbe oder native Events aendern.
            var sliderProperties = ['box-sizing','font-family','font-size','font-weight',
                'font-style','line-height','letter-spacing','text-align'];
            if (window.getComputedStyle) {
                Array.from(row.querySelectorAll('.slider,.slider .handle')).forEach(function (el) {
                    var computed = window.getComputedStyle(el);
                    nativeSliderStyles.push({el:el,values:sliderProperties.map(function (prop) {
                        return {prop:prop,value:computed.getPropertyValue(prop)};
                    })});
                });
            }
            function preserveNativeSliderStyles() {
                nativeSliderStyles.forEach(function (entry) {
                    var computed = window.getComputedStyle(entry.el);
                    entry.values.forEach(function (saved) {
                        if (!saved.value || computed.getPropertyValue(saved.prop) === saved.value) return;
                        var style = entry.el.style;
                        sliderStyleChanges.push({el:entry.el,prop:saved.prop,
                            value:style.getPropertyValue(saved.prop),priority:style.getPropertyPriority(saved.prop)});
                        // Nur Angaben wiederherstellen, die sich tatsaechlich durch
                        // den neuen MSwitch-Container geaendert haben.
                        style.setProperty(saved.prop,saved.value,style.getPropertyPriority(saved.prop));
                    });
                });
            }
            // Die Form-Zugehoerigkeit darf sich durch das Verschieben nicht aendern.
            var controls = [];
            nodes.forEach(function (node) {
                controls = controls.concat(Array.from(node.querySelectorAll('input,select,textarea,button,output')).map(function (el) {
                    return {el:el,form:el.form};
                }));
            });
            function mark(node, cls) {
                if (!node.classList.contains(cls)) {
                    node.classList.add(cls);
                    marks.push({node:node,cls:cls});
                }
            }
            function undo() {
                stopped = true;
                // Geerbte Slider-Angaben wieder freigeben, falls der Umbau rueckgaengig wird.
                sliderStyleChanges.forEach(function (item) {
                    if (item.value) item.el.style.setProperty(item.prop,item.value,item.priority);
                    else item.el.style.removeProperty(item.prop);
                });
                sliderStyleChanges = [];
                // Position jedes Originalknotens ueber einen Kommentar wiederherstellen.
                positions.forEach(function (pos) {
                    if (pos.anchor.parentNode) {
                        pos.anchor.parentNode.insertBefore(pos.node,pos.anchor);
                        pos.anchor.parentNode.removeChild(pos.anchor);
                    }
                });
                translated.forEach(function (item) { item.node.nodeValue=item.value; });
                marks.forEach(function (item) { item.node.classList.remove(item.cls); });
                if (dock.parentNode && !dock.childNodes.length) dock.parentNode.removeChild(dock);
                integrated = false;
            }
            try {
                header.insertAdjacentElement('afterend',dock);
                nodes.forEach(function (node) {
                    var anchor = document.createComment('MSW_EXPERIMENT_FHEMWEB_DEVICEOVERVIEW');
                    node.parentNode.insertBefore(anchor,node);
                    positions.push({node:node,anchor:anchor});
                    // Keine Kopie, kein innerHTML: IDs, Events, jQuery-Widgets und
                    // FHEMWEB-informid/setValueFn bleiben am Originalelement erhalten.
                    dock.appendChild(node);
                    mark(node,'msw-native-overview-block');
                });
                mark(table,'msw-native-overview-table');
                mark(row,'msw-native-overview-row');
                preserveNativeSliderStyles();
                // Den Originaltitel beibehalten, damit eventuelle FHEMWEB-Toggle-
                // Handler funktionsfaehig bleiben. Nur optisch modernisieren.
                Array.from(dock.querySelectorAll('div,span,h1,h2,h3,h4,label,p,caption,th,td')).filter(function (el) {
                    return !row.contains(el) && heading(el);
                }).forEach(function (el) {
                    mark(el,'msw-native-overview-heading');
                    const walker=document.createTreeWalker(el,NodeFilter.SHOW_TEXT);
                    for(let n=walker.nextNode();n;n=walker.nextNode()){
                        if(normalized(n.nodeValue)==='deviceoverview'){
                            translated.push({node:n,value:n.nodeValue});
                            n.nodeValue=texts.device_overview||'Geräteübersicht';
                        }
                    }
                });
                if (controls.some(function (entry) { return entry.el.form !== entry.form; })) {
                    undo(); return;
                }
                integrated = true;
                safeOverview();
                // Sicherheitsleine auch ohne Dateiaenderung (optional Browser-Konsole).
                mswExports.MSwitch_Modern_Restore_DeviceOverview=window.MSwitch_Modern_Restore_DeviceOverview= undo;
            } catch (ignore) {
                undo();
            }
        }
        // Erst nach den nativen FHEMWEB-Load-Handlern / Widget-Initialisierungen.
        // Kurze Wiederholungen nur fuer verzoegert aufgebaute Uebersichten.
        function afterLoad() {
            [0,200,800,1800].forEach(function (delay) {
                window.setTimeout(tryMove,delay);
            });
        }
        if (document.readyState === 'complete') afterLoad();
        else mswListen(window,'load',afterLoad,{once:true});
    })();
    // Nur Original-Elemente der eigenen FHEMWEB-Detailseite, keine Kopien.
    (function integrateMobileSettings() {
        var device = root.getAttribute('data-msw-device');
        var content = root.closest('#content');
        if (!device || !content || !window.matchMedia) return;
        try {
            if (new URL(window.location.href).searchParams.get('detail') !== device) return;
        } catch (ignore) { return; }
        var media = window.matchMedia('(max-width:720px)');
        var dock = null, toolbar = null, commandCard = null, footer = null, positions = [], controls = [];
        var open = false, stopped = false;
        var german = root.getAttribute('data-language') === 'de';
        function identify(node) {
            var elements = [node].concat(Array.from(node.querySelectorAll('select[id],select[name],form[id],div.makeTable,table,caption,th,td,h2,h3,h4,div,span,strong,label')));
            var commands = false, details = false;
            elements.forEach(function (el) {
                var id = el.id || '', name = el.getAttribute('name') || '';
                ['set','get','attr'].forEach(function (cmd) {
                    if (id === 'sel_'+cmd+device || name === 'sel_'+cmd+device ||
                        id === 'sel_'+cmd || name === 'sel_'+cmd) commands = true;
                });
                if (el.matches('div,span,strong,label,caption,th,td,h2,h3,h4,table')) {
                    var title = String(el.textContent || '').trim().toLowerCase();
                    if (/^(internals|readings|attributes|attribute|interne werte)$/.test(title)) details = true;
                    if (/^(internals|readings|attributes)$/.test(id.toLowerCase())) details = true;
                }
            });
            return {commands:commands,details:details};
        }
        function locate() {
            var marker = document.getElementById('msw-native-settings-end');
            if (!marker || !content.contains(marker)) return null;
            // Die Endmarke steht hinter dem vollstaendigen Modul inkl. Hilfeleiste.
            // Bei einem FHEMWEB-Wrapper auch eine Ebene weiter aussen suchen.
            for (var edge=marker; edge && edge!==content; edge=edge.parentElement) {
                var parent=edge.parentElement;
                if (!parent || !parent.matches('div,section,main,article,form,td')) continue;
                var nodes = Array.from(parent.children).slice(Array.from(parent.children).indexOf(edge)+1)
                    .filter(function (el) {
                        return !el.matches('script,style,link,template,meta,dialog,#rawDef,.ui-dialog,.ui-widget-overlay') &&
                            !el.contains(root) && !root.contains(el);
                    });
                var flags = nodes.map(identify);
                // Bei unbekannter Detailstruktur offen lassen statt fremde Felder ausblenden.
                if (flags.some(function (f) {return f.commands;}) && flags.some(function (f) {return f.details;})) {
                    return {parent:parent,nodes:nodes};
                }
            }
            return null;
        }
        // Native div[cmd] enthalten auch die dynamisch erzeugten Widgets und Hilfe.
        // Ganze Command-Container verschieben, nie einzelne Select-Boxen kopieren.
        function commandContainers(node) {
            var list = [node].concat(Array.from(node.querySelectorAll('div[cmd],form[cmd]')));
            return list.filter(function (el) {
                if (!el.matches('div[cmd],form[cmd]')) return false;
                var cmd = el.getAttribute('cmd');
                if (['set','get','attr'].indexOf(cmd)<0) return false;
                return [el].concat(Array.from(el.querySelectorAll('select[id],select[name]'))).some(function (select) {
                    return select.id==='sel_'+cmd+device || select.getAttribute('name')==='sel_'+cmd+device ||
                        select.id==='sel_'+cmd || select.getAttribute('name')==='sel_'+cmd;
                });
            });
        }
        function moveOriginal(node,target) {
            var anchor=document.createComment('MSW_EXPERIMENT_MOBILE_FHEM_SETTINGS');
            node.parentNode.insertBefore(anchor,node);
            positions.push({node:node,anchor:anchor});
            target.appendChild(node);
        }
        function relocateNativeFooter() {
            if (!dock || !commandCard) return;
            var marker=document.getElementById('msw-native-settings-end');
            if (!marker) return;
            function outsideModule(node) {
                return node && content.contains(node) && !root.contains(node) &&
                    !dock.contains(node) &&
                    !(commandCard.contains(node) && (node.nodeType===1?node:node.parentElement).closest('[cmd],.msw-help-toolbar-modern')) &&
                    !!(marker.compareDocumentPosition(node)&Node.DOCUMENT_POSITION_FOLLOWING);
            }
            function footerLabel(text) {
                text=String(text||'').trim().replace(/\s+/g,' ');
                if (/^(?:hilfe\s+(?:zu|fuer|für)|help\s+(?:for|on|about))\s+mswitch\b|^mswitch\s+(?:help|hilfe)\b/i.test(text)) return 'help';
                if (/forum\.fhem\.de/i.test(text) && /kopier|copy/i.test(text)) return 'forum';
                return '';
            }
            // Textknoten erkennen, auch wenn FHEMWEB keine eigene ID oder
            // keinen umschliessenden Container fuer die Fusszeile erzeugt.
            var matches=[];
            var walker=document.createTreeWalker(content,NodeFilter.SHOW_TEXT);
            for (var t=walker.nextNode();t;t=walker.nextNode()) {
                if (!outsideModule(t) || !footerLabel(t.nodeValue)) continue;
                var parent=t.parentElement;
                if (!parent || parent.closest('script,style,option,select,textarea,pre')) continue;
                var label=parent.closest('a,button,label') || (parent!==content && parent.childNodes.length===1 ? parent : t);
                if (outsideModule(label) && !matches.some(function(m){return m.node===label;})) {
                    matches.push({node:label,kind:footerLabel(t.nodeValue)});
                }
            }
            if (!matches.length) return;
            function ensureFooter() {
                if (!footer) {
                    footer=document.createElement('div');
                    footer.className='msw-native-footer';
                    dock.appendChild(footer);
                }
                return footer;
            }
            function safeMove(node) {
                if (!outsideModule(node)) return;
                var el=node.nodeType===1?node:node.parentElement;
                if (!el) return;
                var form=el.closest('form');
                if (form && form!==dock.closest('form') && form!==el) return;
                if (node.nodeType===1 && (el===content || el.contains(root) || el.contains(commandCard) || el.contains(dock))) return;
                moveOriginal(node,ensureFooter());
            }
            // Die Kopierauswahl wird anhand der zugehoerigen Forum-Beschriftung
            // gefunden, nie anhand eines beliebigen Selects in den Readings.
            matches.forEach(function (m) {
                if (m.kind!=='forum') return;
                var el=m.node.nodeType===1?m.node:m.node.parentElement;
                var select=null, wrapper=null;
                for (var p=el;p && p!==content && !p.contains(root) && !p.contains(commandCard) && !p.contains(dock);p=p.parentElement) {
                    var opts=Array.from(p.querySelectorAll('select')).filter(outsideModule);
                    if (opts.length===1 && !identify(p).commands && !identify(p).details &&
                        String(p.textContent||'').trim().length<800) {select=opts[0];wrapper=p;break;}
                    if (opts.length>1 || identify(p).commands || identify(p).details) break;
                }
                if (!select && m.node.nodeType===3) {
                    for (var sibling=m.node.nextSibling, count=0;sibling && count<8;sibling=sibling.nextSibling,count++) {
                        if (sibling.nodeType===3 && !String(sibling.nodeValue||'').trim()) continue;
                        if (sibling.nodeType!==1) break;
                        if (sibling.matches('br,wbr')) continue;
                        if (outsideModule(sibling) && sibling.matches('select')) {select=sibling;wrapper=sibling;}
                        break;
                    }
                }
                if (!select) {
                    var cursor=el;
                    for (var depth=0;cursor && depth<3 && cursor!==content && !select;depth++,cursor=cursor.parentElement) {
                        var next=cursor.nextElementSibling;
                        for(var i=0;next && i<4;i++,next=next.nextElementSibling) {
                            if (!outsideModule(next)) break;
                            if (next.matches('br,wbr') || !String(next.textContent||'').trim() && !next.matches('select,input')) continue;
                            if (identify(next).commands || identify(next).details) break;
                            var opts=next.matches('select')?[next]:Array.from(next.querySelectorAll('select')).filter(outsideModule);
                            if (opts.length===1) {select=opts[0];wrapper=next;break;}
                            break;
                        }
                    }
                }
                m.select=select;m.wrapper=wrapper;
            });
            matches.forEach(function(m) {
                // Behalte Beschriftung und native Auswahl in Originalreihenfolge.
                if (m.kind==='forum' && m.wrapper && m.wrapper.contains(m.node)) {
                    safeMove(m.wrapper);
                } else {
                    safeMove(m.node);
                    if (m.kind==='forum' && m.select) safeMove(m.wrapper || m.select);
                }
            });
        }
        function update() {
            if (!dock || !toolbar) return;
            var button=toolbar.querySelector('button');
            dock.classList.toggle('msw-native-settings-closed',!open);
            button.setAttribute('aria-expanded',String(open));
            var label = german ? (open?'FHEM-Einstellungen schliessen':'FHEM-Einstellungen oeffnen') :
                (open?'Close FHEM settings':'Open FHEM settings');
            button.setAttribute('aria-label',label);
            button.title=label;
        }
        function restore() {
            positions.forEach(function (p) {
                if (p.anchor.parentNode) {
                    p.anchor.parentNode.insertBefore(p.node,p.anchor);
                    p.anchor.remove();
                }
            });
            positions=[];
            if (dock) dock.remove();
            if (toolbar) toolbar.remove();
            if (commandCard) commandCard.remove();
            dock=null; toolbar=null; commandCard=null; footer=null; controls=[]; open=false;
        }
        function refreshTheme() {
            if (!dock || !toolbar) return;
            ['--msw-bg','--msw-card','--msw-ink','--msw-muted','--msw-border','--msw-accent','--msw-soft'].forEach(function (prop) {
                var value=root.style.getPropertyValue(prop);
                if (value) {dock.style.setProperty(prop,value); toolbar.style.setProperty(prop,value); if (commandCard) commandCard.style.setProperty(prop,value);}
            });
        }
        function sync() {
            if (stopped || !root.isConnected) {restore();return;}
            if (!media.matches) {restore();return;}
            if (document.readyState!=='complete') return;
            if (dock) {relocateNativeFooter();refreshTheme();return;}
            var group=locate();
            if (!group || !group.nodes.length) return;
            try {
                dock=document.createElement('div');
                dock.id='msw-native-settings-panel';
                dock.className='msw-native-settings-panel';
                dock.setAttribute('role','region');
                dock.setAttribute('aria-label',german?'FHEM-Einstellungen':'FHEM settings');
                toolbar=document.createElement('div');
                toolbar.className='msw-native-settings-toggle';
                var button=document.createElement('button');
                button.type='button';
                button.setAttribute('aria-controls',dock.id);
                // Gemeinsames Zahnrad fuer alle mobilen Detailansichten einschliesslich Config.
                button.innerHTML='<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M10 3h4l.6 2.5 2 .9 2.3-1.3 2 3.5-1.9 1.8v2.3l1.9 1.8-2 3.5-2.3-1.3-2 .9L14 21h-4l-.6-2.5-2-.9-2.3 1.3-2-3.5L5 13.6v-2.3L3.1 9.5l2-3.5 2.3 1.3 2-.9z"/><circle cx="12" cy="12" r="3"/></svg>';
                button.addEventListener('click',function () {open=!open;update();});
                toolbar.appendChild(button);
                group.nodes.forEach(function (node) {
                    controls=controls.concat(Array.from(node.querySelectorAll('input,select,textarea,button,output')).map(function (el) {return {el:el,form:el.form};}));
                });
                commandCard=document.createElement('div');
                commandCard.className='msw-native-command-card';
                commandCard.setAttribute('role','group');
                commandCard.setAttribute('aria-label',german?'Set, Get und Attribute':'Set, Get and attributes');
                group.parent.insertBefore(commandCard,group.nodes[0]);
                // Werkzeugleiste innerhalb des Moduls, nicht zwischen nativen FHEM-Floats.
                root.appendChild(toolbar);
                group.parent.insertBefore(dock,group.nodes[0]);
                // Nur vollstaendige native Befehls-Container abtrennen. Damit
                // bleiben Hilfe/Forum und sonstige Detaildaten im Klappbereich.
                // Keine Form-Grenze durchtrennen; unsichere Gruppen sichtbar lassen.
                group.nodes.forEach(function (node) {
                    var flags=identify(node);
                    var commandNodes=commandContainers(node);
                    var candidates=commandNodes.filter(function (el) {
                        return !commandNodes.some(function (other) {return other!==el && other.contains(el);});
                    });
                    var units=[];
                    candidates.forEach(function (el) {
                        var form=el.closest('form');
                        var unit=form && node.contains(form) && !identify(form).details ? form : el;
                        if (form && form!==unit && node.contains(form)) return;
                        if (units.indexOf(unit)<0) units.push(unit);
                    });
                    if (units.indexOf(node)>=0) {
                        moveOriginal(node,commandCard);
                        return;
                    }
                    units.forEach(function (unit) {
                        if (node.contains(unit)) moveOriginal(unit,commandCard);
                    });
                    if (identify(node).commands) {
                        // Fallback fuer unbekannte oder untrennbare native Formulare.
                        moveOriginal(node,commandCard);
                    } else {
                        moveOriginal(node,dock);
                    }
                });
                if (!commandCard.children.length) {restore();stopped=true;return;}
                // Hilfe Set/Get/Attr kompakt in derselben Karte; nur eigene Toolbar.
                var localHelp=root.parentElement.querySelector('.msw-help-toolbar-modern');
                if (localHelp && !commandCard.contains(localHelp) && !root.contains(localHelp) &&
                    localHelp.closest('form')===commandCard.closest('form')) moveOriginal(localHelp,commandCard);
                relocateNativeFooter();
                // Keine Form-Zugehoerigkeit veraendern; im Zweifel sofort zurueck.
                if (controls.some(function (c) {return c.el.form!==c.form;})) {restore();stopped=true;return;}
                refreshTheme();
                update();
            } catch (ignore) {restore();stopped=true;}
        }
        function afterLoad() {
            // Erst nach nativer Widget-Initialisierung einklappen.
            [0,200,800,1800].forEach(function (delay) {window.setTimeout(sync,delay);});
        }
        if (document.readyState==='complete') afterLoad();
        else mswListen(window,'load',afterLoad,{once:true});
        if (media.addEventListener) mswListen(media,'change',sync);
        else if (media.addListener) {media.addListener(sync);mswAbort.signal.addEventListener('abort',function(){media.removeListener(sync)});}
        // Sofortiger Ruecksetzpunkt fuer die laufende Seite.
        mswExports.MSwitch_Modern_Restore_Mobile_FhemSettings=window.MSwitch_Modern_Restore_Mobile_FhemSettings=function () {stopped=true;restore();};
    })();
    function highlightResource(field,mark){
        mark.classList.add('msw-event-jump');
        requestAnimationFrame(()=>requestAnimationFrame(()=>{
            if(!field.isConnected)return;
            if(field.matches('input,select') && !field.disabled)field.focus({preventScroll:true});
            mark.scrollIntoView({block:'center',behavior:'instant'});
            setTimeout(()=>mark.classList.remove('msw-event-jump'),6000);
        }));
    }
    function resourceAttribute(){
        const url=new URL(location.href),name=root.getAttribute('data-msw-device');
        if(url.searchParams.get('detail')!==name)return;
        const key=url.searchParams.get('mswResource');
        const attr=key==='history'?'MSwitch_HistoryLimit':key==='loglimit'?'MSwitch_LogMaxMB':null;
        if(!attr)return;
        function selectAttribute(){
            if(!root.isConnected)return;
            const form=Array.from(document.querySelectorAll('.makeSelect[cmd="attr"]')).find(el=>el.getAttribute('dev')===name);
            const select=form?.querySelector('select[id^="sel_attr"]')||document.getElementById('sel_attr'+name.replace(/\./g,'_'));
            if(!select||!Array.from(select.options).some(o=>o.value===attr))return;
            const toggle=root.querySelector('.msw-native-settings-toggle button[aria-expanded="false"]');
            if(toggle && !select.getClientRects().length)toggle.click();
            select.value=attr;
            select.dispatchEvent(new Event('change',{bubbles:true}));
            url.searchParams.delete('mswResource');
            history.replaceState(history.state,'',url.href);
            highlightResource(select,select.closest('.makeSelect')||select);
        }
        const ready=()=>setTimeout(selectAttribute,250);
        if(document.readyState==='complete')ready();else mswListen(window,'load',ready,{once:true});
    }
    resourceAttribute();
    // MSW_MODULMODE_MODERN: only theme and native overview, no editor hooks.
    if (root.getAttribute('data-msw-module-view') === '1') { if(jump7)focusJumpLog(); return; }
    var active = null;
    var lockedTabs = new Set();
    var tabHistory = [];
    var edited = {};
    var tabs = Array.from(root.querySelectorAll('[data-msw-tab]'));
    var panels = Array.from(root.querySelectorAll('[data-msw-panel]'));
    var allLockButton = root.querySelector('[data-msw-lock-all]');
    var allDisclosureButton = root.querySelector('[data-msw-disclosure-all]');
    // Nach expliziter Sammelaktion sollen auch inaktive Bereiche ihren
    // gewaehlten Zustand beim spaeteren Tabwechsel behalten.
    var respectDisclosureState = false;
    var distributorDetails = root.querySelector('.msw-modern-distributor-details');
    var statisticsDetails = root.querySelector('.msw-modern-statistics-details');
    var statisticsContent = root.querySelector('.msw-modern-statistics-content');
    var statisticsRequest = 0;
    var statisticsPending = false;
    function statisticsText(key, german, english) {
        var label = texts[key];
        return typeof label === 'string' && label !== '['+key+']' ? label :
            (root.getAttribute('data-language') === 'de' ? german : english);
    }
    function statisticsStatus(message) {
        var status = document.createElement('span');
        status.setAttribute('role','status');
        status.textContent = message;
        statisticsContent.replaceChildren(status);
    }
    function renderStatistics(response) {
        // Originalausgabe von get DEVICE statistics: Tabellen und Auswahlfelder.
        // Der alte Renderer hat drei fehlerhafte Select-Endmarker /<select>.
        // Nur fuer diese eingebettete Ansicht korrigieren, GetFn unveraendert.
        var source = document.createElement('template');
        source.innerHTML = String(response == null ? '' : response).replace(/\/<select>/gi,'</select>');
        // Keine Attribute aus Eventnamen/Antworten (onclick, style, usw.) und
        // keinen ausfuehrbaren HTML-Code in die Seite uebernehmen.
        var supported = new Set(['TABLE','TBODY','THEAD','TFOOT','TR','TD','TH','HR','SELECT','OPTION','SPAN','BR','B','STRONG']);
        function transfer(from,to) {
            Array.from(from.childNodes).forEach(function (node) {
                if (node.nodeType === 3) {
                    to.appendChild(document.createTextNode(node.textContent));
                    return;
                }
                if (node.nodeType !== 1 || !supported.has(node.tagName)) return;
                var clean = document.createElement(node.tagName.toLowerCase());
                if (node.tagName === 'TD' || node.tagName === 'TH') {
                    if (node.hasAttribute('colspan')) clean.colSpan = node.colSpan;
                    if (node.hasAttribute('rowspan')) clean.rowSpan = node.rowSpan;
                }
                if (node.tagName === 'SELECT') {
                    var row = node.closest('tr');
                    var label = row && row.cells.length ? row.cells[0].textContent.trim() :
                        statisticsText('statistics_heading','Statistik','Statistics');
                    clean.setAttribute('aria-label',label);
                }
                transfer(node,clean);
                to.appendChild(clean);
            });
        }
        var fragment = document.createDocumentFragment();
        transfer(source.content,fragment);
        if (!fragment.textContent.trim()) {
            statisticsStatus(statisticsText('statistics_error','Statistik konnte nicht geladen werden.','Unable to load statistics.'));
            return;
        }
        statisticsContent.replaceChildren(fragment);
    }
    function refreshStatistics() {
        if (!statisticsContent || statisticsPending) return;
        var request = ++statisticsRequest;
        statisticsPending = true;
        statisticsContent.setAttribute('aria-busy','true');
        statisticsStatus(statisticsText('statistics_loading','Statistik wird geladen ...','Loading statistics ...'));
        function finish(response, failed) {
            if (request !== statisticsRequest || !statisticsPending) return;
            statisticsPending = false;
            statisticsContent.setAttribute('aria-busy','false');
            if (failed) statisticsStatus(statisticsText('statistics_error','Statistik konnte nicht geladen werden.','Unable to load statistics.'));
            else renderStatistics(response);
        }
        var timeout = window.setTimeout(function () { finish('',true); },15000);
        try {
            // Der MSwitch-Adapter setzt das Token genau einmal.
            window.MSwitchTransport.command(FW_root+'?cmd='+encodeURIComponent('get '+root.getAttribute('data-msw-device')+' statistics')+'&XHR=1',function (response) {
                window.clearTimeout(timeout);
                finish(response,false);
            });
        } catch (ignore) {
            window.clearTimeout(timeout);
            finish('',true);
        }
    }
    // Locks betreffen nur die Sichtbarkeit, nicht die Felder, Event-Zuordnungen
    // oder Schaltlogik. Jeder vorhandene Tab kann unabhaengig gesperrt werden.
    function availableTabs() {
        return tabs.filter(function (item) { return !item.hidden; })
            .map(function (item) { return item.getAttribute('data-msw-tab'); });
    }
    function tabAfterUnlock(closed) {
        var available = availableTabs().filter(function (name) { return name !== closed; });
        var ordered = tabHistory.filter(function (name) { return available.includes(name); });
        available.forEach(function (name) { if (!ordered.includes(name)) ordered.push(name); });
        // Bereits gesperrte Bereiche sichtbar lassen, ohne einen zusaetzlichen
        // ungesperrten Bereich zu oeffnen. Sonst zur letzten Ansicht zurueck.
        return ordered.find(function (name) { return lockedTabs.has(name); }) || ordered[0] || null;
    }
    function allTabsLocked(available) {
        return available.length > 0 && available.every(function (name) { return lockedTabs.has(name); });
    }
    function syncAllTabLock(available) {
        if (!allLockButton) return;
        var locked = allTabsLocked(available);
        allLockButton.disabled = available.length === 0;
        allLockButton.setAttribute('aria-pressed',String(locked));
        allLockButton.setAttribute('data-msw-locked',String(locked));
        var key = locked ? 'tab_unlock_all' : 'tab_lock_all';
        var hint = texts[key];
        if (typeof hint === 'string' && hint && hint !== '['+key+']') {
            allLockButton.title = hint;
            allLockButton.setAttribute('aria-label',hint);
        } else {
            allLockButton.removeAttribute('title');
            allLockButton.removeAttribute('aria-label');
        }
    }
    function toggleAllTabLocks() {
        var available = availableTabs();
        if (!available.length) return;
        var selected = available.includes(active) ? active :
            tabHistory.find(function (name) { return available.includes(name); }) || available[0];
        if (allTabsLocked(available)) {
            // Zur Einzelansicht zurueckkehren, ohne die zuletzt aktive Ansicht zu wechseln.
            lockedTabs.clear();
            activate(selected);
        } else {
            lockedTabs = new Set(available);
            activate(selected);
            // Alle Bereiche wie bei der Einzelauswahl oeffnen. Statistiken
            // werden weiterhin ausschliesslich bei aktivierter Diagnose geladen.
            if (!respectDisclosureState && available.includes('distributor') && distributorDetails) distributorDetails.open = true;
            if (available.includes('diagnosis')) {
                if (!respectDisclosureState && debugDetails) debugDetails.open = true;
                if (!respectDisclosureState && statisticsDetails) statisticsDetails.open = true;
                refreshStatistics();
            }
        }
    }
    function activate(tab) {
        var available = availableTabs();
        active = available.includes(tab) ? tab : null;
        root.toggleAttribute('data-msw-diag-view',active === 'diagnosis');
        if (active) {
            tabHistory = [active].concat(tabHistory.filter(function (name) { return name !== active; }));
        }
        function visible(name) {
            return name === active || lockedTabs.has(name);
        }
        panels.forEach(function (panel) {
            panel.classList.toggle('msw-modern-tab-off', !visible(panel.getAttribute('data-msw-panel')));
        });
        tabs.forEach(function (item) {
            var name = item.getAttribute('data-msw-tab');
            var locked = lockedTabs.has(name);
            item.setAttribute('aria-pressed', String(visible(name)));
            item.setAttribute('data-msw-locked', String(locked));
            var key = locked ? 'tab_unlock' : 'tab_lock';
            var hint = texts[key];
            if (typeof hint === 'string' && hint && hint !== '['+key+']') item.title = hint;
            else item.removeAttribute('title');
        });
        syncAllTabLock(available);
    }
    function actions() {
        return Array.from(root.querySelectorAll('.msw-modern-actions > div[t="1"][idnumber]'));
    }
    // Nur UI-Zustand, niemals Befehle, Readingwerte oder uneingespeicherte Eingaben ablegen.
    // sessionStorage trennt Browser-Tabs; der Device-/Pfadabgleich verhindert Uebernahme
    // auf ein anderes Device. Erst pagehide schreibt den Marker, nicht jeder Seitenwechsel.
    var viewDevice = root.getAttribute('data-msw-device');
    var viewKey = 'MSwitch.modern.save-view.v1';
    var saveIntent = null;
    var viewInitialized = false;
    var saveControlSelector = '#aw_trig,#aw_md,#aw_dist,#aw_dev,#aw_new_dev,[onclick*="formsubmit("]';
    // Auch unmittelbar speichernde Bedienvorgaenge im Modul erfassen.
    var quickSaveSelector = '#aw_addevent,[onclick*="addevice("],[onclick*="deletedevice("],[onclick*="rename("]';
    function disclosureSections() {
        return Array.from(root.querySelectorAll('details[data-msw-view-key]'));
    }
    function disclosureLabel(expanded) {
        var key = expanded ? 'disclosure_collapse_all' : 'disclosure_expand_all';
        var value = texts[key];
        if (typeof value === 'string' && value && value !== '['+key+']') return value;
        if (root.getAttribute('data-language') === 'de') return expanded ? 'Alle zuklappen' : 'Alle aufklappen';
        return expanded ? 'Collapse all' : 'Expand all';
    }
    function syncAllDisclosures() {
        if (!allDisclosureButton) return;
        var sections = disclosureSections();
        var expanded = sections.length > 0 && sections.every(function (section) { return section.open; });
        var label = allDisclosureButton.querySelector('[data-msw-disclosure-label]');
        var caption = disclosureLabel(expanded);
        allDisclosureButton.disabled = !formReady || sections.length === 0;
        allDisclosureButton.setAttribute('data-msw-expanded',String(expanded));
        allDisclosureButton.title = caption;
        if (label) label.textContent = caption;
    }
    function toggleAllDisclosures() {
        var sections = disclosureSections();
        if (!formReady || !sections.length) return;
        var open = !sections.every(function (section) { return section.open; });
        respectDisclosureState = true;
        sections.forEach(function (section) { section.open = open; });
        syncAllDisclosures();
        // Kein Statistik-Abruf fuer eine inaktive Diagnose.
        if (open && statisticsDetails && (active === 'diagnosis' || lockedTabs.has('diagnosis'))) refreshStatistics();
    }
    function branchEditor(row) {
        var editRow = row.querySelector('tr[name$="-EDIT"]');
        var button = row.querySelector('input[type="button"][id$="-BUTTON"][name$="-BUTTON"]');
        if (!editRow || !button) return null;
        return {key:editRow.getAttribute('name'), button:button,
            expanded:editRow.style.display !== 'none' && !editRow.hidden};
    }
    function snapshotView() {
        var opened = disclosureSections().filter(function (details) { return details.open; })
            .map(function (details) { return details.getAttribute('data-msw-view-key'); });
        var branches = actions().map(branchEditor).filter(function (branch) { return branch && branch.expanded; })
            .map(function (branch) { return branch.key; });
        var filter = root.querySelector('#mswitch-id-filter [data-filter-id][aria-pressed="true"]');
        return {device:viewDevice,path:window.location.pathname,tab:active || 'trigger',
            opened:opened,branches:branches,filter:filter ? filter.getAttribute('data-filter-id') : null,
            lockedTabs:Array.from(lockedTabs),tabHistory:tabHistory.slice(),respectDisclosureState:respectDisclosureState};
    }
    function rememberView(maxDelay) {
        if (!viewDevice || jump7) return;
        try {
            saveIntent = {at:Date.now(),maxDelay:maxDelay,view:snapshotView()};
        } catch (ignore) { saveIntent = null; }
    }
    // Der direkte detailsraw-Aufruf setzt den Marker erst nach erfolgreicher
    // Aufbereitung des originalen Befehls, unmittelbar vor location=...
    mswExports.MSwitch_Modern_Remember_View=window.MSwitch_Modern_Remember_View= function () { rememberView(20000); };
    function sameDetail(url) {
        try {
            var target = new URL(url,window.location.href);
            return target.origin === window.location.origin &&
                target.pathname === window.location.pathname &&
                target.searchParams.get('detail') === viewDevice;
        } catch (ignore) { return false; }
    }
    // Kein dauerhaftes Merken der zuletzt besuchten Ansicht. Nur ein Klick
    // auf eine echte Speichern-Funktion oder ein direkter Speicheraufruf.
    mswListen(document,'click',function (event) {
        if (!event.isTrusted) return;
        var target = event.target && event.target.closest ?
            event.target.closest('input[type="button"],input[type="checkbox"],button,a') : null;
        if (target && root.contains(target) && !target.disabled) {
            if (target.matches(saveControlSelector)) { rememberView(20000); return; }
            if (target.matches(quickSaveSelector)) { rememberView(5000); return; }
        }
        // Naechster normaler Klick (auch Navigation nach einem abgebrochenen
        // Speichern) verwirft den nicht verwendeten Marker.
        saveIntent = null;
    },true);
    mswListen(document,'keydown',function (event) {
        if (event.key === 'F5' || (event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'r')
            saveIntent = null;
    },true);
    // Browser mit Navigation API: niemals einen anderen Zielkontext oder
    // Verlaufssprung als Speicher-Neuaufbau werten. Fallback: Abgleich beim Einlesen.
    if (window.navigation && window.navigation.addEventListener) {
        mswListen(window.navigation,'navigate',function (event) {
            if (event.navigationType === 'traverse' ||
                (!event.destination.sameDocument && !sameDetail(event.destination.url))) saveIntent = null;
        });
    }
    mswListen(window,'pagehide',function () {
        try {
            window.sessionStorage.removeItem(viewKey);
            if (!saveIntent || Date.now()-saveIntent.at > saveIntent.maxDelay) return;
            saveIntent.view.departed = Date.now();
            window.sessionStorage.setItem(viewKey,JSON.stringify(saveIntent.view));
        } catch (ignore) { /* Storage gesperrt: normaler Start. */ }
        finally { saveIntent = null; }
    });
    function consumeSavedView() {
        try {
            var raw = window.sessionStorage.getItem(viewKey);
            window.sessionStorage.removeItem(viewKey); // einmalig, auch bei Fremd-Device
            if (!raw) return null;
            var saved = JSON.parse(raw);
            var nav = window.performance && window.performance.getEntriesByType ?
                window.performance.getEntriesByType('navigation')[0] : null;
            if (nav && nav.type === 'back_forward') return null;
            var age = Date.now()-saved.departed;
            if (saved.device !== viewDevice || saved.path !== window.location.pathname ||
                !Number.isFinite(age) || age < 0 || age > 120000 ||
                !Array.isArray(saved.opened) || !Array.isArray(saved.branches)) return null;
            // Bei location.reload() bleibt der Referrer der alten Navigation
            // ggf. erhalten. Origin-only-Referrer enthaelt ebenfalls keine Device-ID.
            if (document.referrer && (!nav || nav.type !== 'reload')) {
                var previous = new URL(document.referrer,window.location.href);
                var originOnly = previous.pathname === '/' && !previous.search;
                if (previous.origin !== window.location.origin ||
                    (!originOnly && !sameDetail(previous.href))) return null;
            }
            return saved;
        } catch (ignore) { return null; }
    }
    var savedView = consumeSavedView();
    if(jump7)savedView=null;
    function restoreViewState(saved) {
        respectDisclosureState = !!(saved && saved.respectDisclosureState);
        var selected = jump7 ? 'diagnosis' : saved ? saved.tab : 'trigger';
        if (!tabs.some(function (tab) { return !tab.hidden && tab.getAttribute('data-msw-tab') === selected; })) {
            var first = tabs.find(function (tab) { return !tab.hidden; });
            selected = first ? first.getAttribute('data-msw-tab') : 'trigger';
        }
        var opened = new Set(saved ? saved.opened : []);
        var expanded = new Set(saved ? saved.branches : []);
        // Original showedit nutzen, solange die Aktionskarte fuer jQuery
        // sichtbar ist. Die Felder werden nicht deaktiviert oder entfernt.
        var branches = root.querySelector('.msw-modern-branch-details');
        if (branches && formReady) {
            activate('actions');
            branches.open = true;
            actions().forEach(function (row) {
                var branch = branchEditor(row);
                if (branch && !branch.button.disabled && branch.expanded !== expanded.has(branch.key)) {
                    branch.button.click();
                }
            });
            refreshActionCards();
        }
        // Der bisherige farbige ID-Filter bleibt unveraendert. Nach Speichern
        // dieselbe ID auswaehlen, sofern sie weiterhin vorhanden ist.
        var filters = Array.from(root.querySelectorAll('#mswitch-id-filter [data-filter-id]'));
        var filterId = saved && saved.filter !== null ? saved.filter : 'all';
        var filter = filters.find(function (entry) { return entry.getAttribute('data-filter-id') === filterId; });
        if (!filter) filter = filters.find(function (entry) { return entry.getAttribute('data-filter-id') === 'all'; });
        if (filter && !filter.disabled && filter.getAttribute('aria-pressed') !== 'true') filter.click();
        disclosureSections().forEach(function (details) {
            var key = details.getAttribute('data-msw-view-key');
            // Der Verteiler ist beim normalen Start standardmaessig ausgeklappt.
            // Nach Speichern gilt der zuletzt gewaehlte Zustand.
            details.open = (jump7 && key === 'log') || opened.has(key) || (!saved && key === 'distributor');
        });
        // Locks nur bei der vorhandenen Speicher-Wiederherstellung uebernehmen.
        // Ein normaler neuer Seitenaufruf beginnt ohne Locks.
        var available = availableTabs();
        var savedLocks = saved && Array.isArray(saved.lockedTabs) ? saved.lockedTabs :
            (saved && saved.distributorLocked === true ? ['distributor'] : []);
        lockedTabs = new Set(savedLocks.filter(function (name) { return available.includes(name); }));
        var savedHistory = saved && Array.isArray(saved.tabHistory) ? saved.tabHistory :
            (saved && saved.returnTab ? [saved.returnTab] : []);
        tabHistory = Array.from(new Set(savedHistory.filter(function (name) { return available.includes(name); })));
        activate(selected);
        syncAllDisclosures();
        // Auch eine neben einem anderen Tab wiederhergestellte Diagnose aktualisieren.
        if (active === 'diagnosis' || lockedTabs.has('diagnosis')) refreshStatistics();
    }
    // Zurueck-/Vorwaerts-Cache ist ein normaler Aufruf, kein Speichern.
    mswListen(window,'pageshow',function (event) {
        if (!event.persisted) return;
        saveIntent = null;
        consumeSavedView();
        savedView = null;
        restoreViewState(null);
    });
    function routeSelects() {
        return Array.from(root.querySelectorAll('#Distributor select[id^="ideventID"]'));
    }
    function syncBranchTitle(header, table, expanded) {
        // Eigene Develop_Affected-Vorlagen nicht automatisch umbauen.
        if (!table.classList.contains('msw-branch-editor')) return;
        var legacyButton = header.parentElement.querySelector('input[type="button"][id$="-BUTTON"][name$="-BUTTON"]');
        var title = header.querySelector('.mswitch-id-title');
        if (!legacyButton || !title) return;
        var toggle = header.querySelector('button.msw-branch-title-toggle');
        if (!toggle) {
            toggle = document.createElement('button');
            toggle.type = 'button';
            toggle.className = 'msw-branch-title-toggle';
            // Nur den eigentlichen Device-Namen umschliessen, niemals Gruppen-,
            // Umbenennungs- oder Debug-Felder. Originalspan inkl. ID-Farbe erhalten.
            title.parentNode.insertBefore(toggle,title);
            toggle.appendChild(title);
            toggle.addEventListener('click', function () {
                if (legacyButton.disabled) return;
                legacyButton.click();
                // Auch wenn showedit die Weitergabe des Clicks unterbindet.
                window.setTimeout(refreshActionCards,0);
            });
            // Alias und ID-Badge gehoeren ebenfalls zum Titel; andere Controls nicht.
            header.addEventListener('click', function (event) {
                var target = event.target;
                if (!target || !target.closest || target.closest('button,input,select,textarea,a,label,[role="button"],[contenteditable="true"]')) return;
                if (target.closest('.mswitch-id-title,.msw-modern-id-badge')) toggle.click();
            });
            header.classList.add('msw-branch-title-ready');
            // Erst nach erfolgreichem Aufbau des neuen Schalters optisch ausblenden.
            // Kein disabled/display:none: editall/closeall und showedit nutzen ihn weiter.
            legacyButton.classList.add('msw-branch-edit-proxy');
            legacyButton.tabIndex = -1;
            legacyButton.setAttribute('aria-hidden','true');
        }
        toggle.disabled = legacyButton.disabled;
        toggle.setAttribute('aria-expanded',String(expanded));
        toggle.title = expanded ? (texts.branch_collapse)
            : (texts.branch_expand);
    }
    function refreshActionCards() {
        actions().forEach(function (row) {
            var editRow = row.querySelector('tr[name$="-EDIT"]');
            var table = row.querySelector('table');
            var header = table && table.querySelector('tbody > tr:first-child > td:first-child');
            if (!header || !editRow) return;
            var expanded = editRow.style.display !== 'none' && !editRow.hidden;
            row.classList.toggle('msw-modern-expanded',expanded);
            row.classList.add('msw-modern-card-ready');
            var select = row.querySelector("select[name^='idreihe']");
            var option = select && select.options[select.selectedIndex];
            var id = select ? select.value : row.getAttribute('idnumber');
            var title = row.querySelector('.mswitch-id-title');
            var color = (option && option.getAttribute('data-mswitch-id-color')) || (title && title.style.color) || 'inherit';
            var badge = header.querySelector('.msw-modern-id-badge');
            if (!badge) {
                badge = document.createElement('span');
                badge.className = 'msw-modern-id-badge';
                header.appendChild(badge);
            }
            badge.textContent = 'ID ' + (id && id !== '0' ? id : '-');
            badge.style.color = color;
            syncBranchTitle(header,table,expanded);
            var saveRow=table.querySelector('tr[id$="-SAVE-BUTTON"]');
            if(saveRow && !header.querySelector('.msw-single-save')) {
                var save=document.createElement('button');
                save.type='button';save.className='msw-single-save';
                save.textContent=texts.branch_save||'Save';
                badge.after(save);
                var hint=document.createElement('span');hint.style.marginLeft='6px';save.after(hint);
                var key=saveRow.id.slice(0,-12);var base=document.getElementById(key+'-SAVE');
                var fields=['cmdon','cmdoff','cmdonopt','cmdoffopt','onatdelay','offatdelay','timesetoff','timeseton','conditionon','conditionoff','repeatcount','repeattime','reihe','idreihe','cmdcomment','exit1','exit2','showreihe','repeatcond','countdownon','countdownoff'];
                var liveSnapshot=function(){return JSON.stringify(fields.map(function(field){var els=document.getElementsByName(field+key);var el=els[0];if(!el)return null;return ['exit1','exit2','repeatcond'].includes(field)?el.checked:$(els).val();}));};
                if(base){if(base.value==='empty')base.value=generatesaved(key);base.mswLiveSnapshot=liveSnapshot;base.mswLiveBaseline=liveSnapshot();}
                var update=function(){var dirty=base && liveSnapshot()!==base.mswLiveBaseline;hint.textContent=dirty?(texts.branch_unsaved||'Unsaved'):'';save.style.background=dirty?'var(--msw-accent)':'var(--msw-card)';save.style.color=dirty?'white':'var(--msw-accent)';queueDirtyCheck();};
                if(base)base.mswLiveUpdate=update;
                save.style.cssText='margin-left:10px;padding:5px 10px;border:1px solid var(--msw-border);border-radius:5px;cursor:pointer';
                var onEdit=function(e){if(row.contains(e.target)||fields.some(function(f){return e.target.name===f+key;}))setTimeout(update,0);};
                document.addEventListener('input',onEdit,true);
                document.addEventListener('change',onEdit,true);
                document.addEventListener('click',onEdit,true);
                var saveObserver = new MutationObserver(update);
                saveObserver.observe(saveRow,{attributes:true,attributeFilter:['style']});
                row.mswCleanup = function () {
                    ['input','change','click'].forEach(function (type) { document.removeEventListener(type,onEdit,true); });
                    saveObserver.disconnect();
                };
                save.addEventListener('click',function(e){e.stopPropagation();formsubmit(saveRow.id.slice(0,-12));});
                saveRow.style.setProperty('visibility','collapse');update();
            }
            var all=document.getElementById('msw-save-all');if(all)all.value=texts.branch_save_all||'All branches save';
        });
    }
    function scrollToRoute(select) {
        var cmd = document.getElementById(select.id.replace(/^ideventID/, 'ideventCMD'));
        var direction = cmd && cmd.value === '2' ? 'off' : 'on';
        var id = Number(select.value);
        requestAnimationFrame(function () {
            if (active !== 'actions' || !select.isConnected) return;
            var target, fallback;
            actions().some(function (row) {
                var choice = row.querySelector("select[name^='idreihe']");
                if (Number(choice ? choice.value : row.getAttribute('idnumber')) !== id ||
                    !row.getClientRects().length) return false;
                fallback = fallback || row;
                var field = row.querySelector("select[name^='cmd" + direction + "'],textarea[name^='cmd" + direction + "opt']");
                if (!field || !field.value.trim() || field.value === 'no_action') return false;
                target = field.getClientRects().length ? field : row;
                return true;
            });
            target = target || fallback || root.querySelector('#mswitch-id-filter') || root.querySelector('.msw-modern-branch-details');
            if (target) target.scrollIntoView({block:'center',behavior:window.matchMedia('(prefers-reduced-motion: reduce)').matches?'instant':'smooth'});
        });
    }
    var formReady = false;
    function enrich() {
        if (formReady) refreshActionCards();
        var routes = routeSelects();
        routes.forEach(function (select) {
            if (select.nextElementSibling && select.nextElementSibling.hasAttribute('data-msw-route')) return;
            var button = document.createElement('button');
            button.type = 'button';
            button.className = 'msw-modern-control msw-modern-route';
            button.setAttribute('data-msw-route','');
            button.textContent = texts.tab_actions;
            button.title = texts.route_title;
            button.addEventListener('click', function () {
                activate('actions');
                // Beim direkten Sprung aus dem Event-Verteiler den Zielbereich sichtbar machen.
                var branches = root.querySelector('.msw-modern-branch-details');
                if (branches) branches.open = true;
                var filter = Array.from(root.querySelectorAll('#mswitch-id-filter [data-filter-id]')).find(function (entry) {
                    return entry.getAttribute('data-filter-id') === select.value;
                });
                if (filter && !filter.disabled) filter.click();
                else {
                    var all = root.querySelector('#mswitch-id-filter [data-filter-id="all"]');
                    if (all && !all.disabled) all.click();
                }
                scrollToRoute(select);
            });
            select.insertAdjacentElement('afterend',button);
        });
    }
    // Nur die vom Ausloeser abhaengigen Karten erneuern; Befehlszweige bleiben im DOM.
    var triggerDistributorObserver;
    function observeTriggerDistributor() {
        if (triggerDistributorObserver) triggerDistributorObserver.disconnect();
        var distributor = root.querySelector('#Distributor');
        if (distributor && typeof MutationObserver !== 'undefined') {
            triggerDistributorObserver = new MutationObserver(function () { enrich(); });
            triggerDistributorObserver.observe(distributor,{childList:true,subtree:true});
        }
    }
    mswExports.MSwitch_Modern_RefreshTriggerPanels=window.MSwitch_Modern_RefreshTriggerPanels= function (fresh, replaceDependents) {
        if (!fresh || fresh.getAttribute('data-msw-device') !== viewDevice) throw new Error('MSwitch detail mismatch');
        function detail(container,key) {
            return container.querySelector('details[data-msw-view-key="'+key+'"]');
        }
        var trigger = detail(root,'trigger-0'), nextTrigger = detail(fresh,'trigger-0');
        if (!trigger || !nextTrigger) throw new Error('MSwitch trigger missing');
        var warnings = fresh.querySelector('#msw-trigger-notices');
        if (!warnings) throw new Error('MSwitch notices missing');
        var keys = ['trigger-1','distributor','trigger-3'];
        if (!detail(fresh,'trigger-3')) throw new Error('MSwitch trigger details missing');
        trigger.setAttribute('data-msw-configured',nextTrigger.getAttribute('data-msw-configured'));
        trigger.querySelector('summary').replaceWith(document.importNode(nextTrigger.querySelector('summary'),true));
        var oldAlert = trigger.querySelector('.msw-trig-alert'), newAlert = nextTrigger.querySelector('.msw-trig-alert');
        if (oldAlert && newAlert) oldAlert.replaceWith(document.importNode(newAlert,true));
        var oldWarnings = root.querySelector('#msw-trigger-notices');
        if (oldWarnings) oldWarnings.replaceWith(document.importNode(warnings,true));
        window.MSwitch_UndoReplace(root,fresh);
        if (replaceDependents) {
            var anchor = trigger.closest('[data-msw-panel]');
            keys.forEach(function (key) {
                var oldDetail = detail(root,key), newDetail = detail(fresh,key);
                var oldPanel = oldDetail && oldDetail.closest('[data-msw-panel]');
                if (newDetail) {
                    var panel = document.importNode(newDetail.closest('[data-msw-panel]'),true);
                    var inserted = detail(panel,key);
                    if (oldDetail) inserted.open = oldDetail.open;
                    if (oldPanel) oldPanel.remove();
                    anchor.after(panel);
                    anchor = panel;
                    inserted.addEventListener('toggle',syncAllDisclosures);
                } else if (oldPanel) oldPanel.remove();
            });
            distributorDetails = detail(root,'distributor');
            panels = Array.from(root.querySelectorAll('[data-msw-panel]'));
            tabs.forEach(function (item) {
                var name = item.getAttribute('data-msw-tab');
                item.hidden = !panels.some(function (panel) { return panel.getAttribute('data-msw-panel') === name; });
                if (item.hidden) lockedTabs.delete(name);
            });
            // Nur Testevent-Listen der Befehlszweige aktualisieren, nie deren Konfiguration.
            root.querySelectorAll('.msw-modern-actions select[id^="checkon"],.msw-modern-actions select[id^="checkoff"]').forEach(function (select) {
                var source = fresh.querySelectorAll('.msw-modern-actions select[id^="checkon"],.msw-modern-actions select[id^="checkoff"]');
                var match = Array.from(source).find(function (entry) { return entry.id === select.id; });
                if (!match) return;
                var value = select.value;
                select.replaceChildren.apply(select,Array.from(match.options).map(function (option) { return document.importNode(option,true); }));
                if (Array.from(select.options).some(function (option) { return option.value === value; })) select.value = value;
            });
            observeTriggerDistributor();
            delete edited.distributor;
            window.MSwitch_Modern_DirtySaved(['trigger-1','trigger-3','distributor']);
        }
        if (replaceDependents) delete edited.trigger;
        tabs.forEach(function (item) {
            if (!edited[item.getAttribute('data-msw-tab')] && item.hasAttribute('data-msw-edited')) {
                item.removeAttribute('data-msw-edited');
                var last = item.lastChild;
                if (last && last.nodeType === 3 && last.textContent === ' *') last.remove();
            }
        });
        activate(availableTabs().includes(active) ? active : 'trigger');
        enrich();
        syncAllDisclosures();
        saveIntent = null;
        syncHeaderIssues();
    };
    tabs.forEach(function (item) {
        item.hidden = !panels.some(function (panel) {
            return panel.getAttribute('data-msw-panel') === item.getAttribute('data-msw-tab');
        });
        item.addEventListener('click', function (event) {
            var tab = item.getAttribute('data-msw-tab');
            // Auch bei gesperrtem Verteiler kann dessen Tab den Inhalt aufklappen.
            if (event.detail > 1) return;
            if (!respectDisclosureState && tab === 'distributor' && distributorDetails) distributorDetails.open = true;
            // Gesperrte Bereiche sind bereits sichtbar. Andere Bereiche nicht
            // waehrend eines Doppelklicks ausblenden; Diagnose nur einmal laden.
            if (lockedTabs.has(tab)) {
                root.toggleAttribute('data-msw-diag-view',tab === 'diagnosis');
                if (tab === 'diagnosis' && debugDetails) debugDetails.open=true;
                return;
            }
            activate(tab);
            if (!respectDisclosureState && tab === 'diagnosis' && debugDetails) debugDetails.open = true;
            if (tab === 'diagnosis') {
                if (!respectDisclosureState && statisticsDetails) statisticsDetails.open = true;
                refreshStatistics();
            }
        });
        item.addEventListener('dblclick', function (event) {
            event.preventDefault();
            var tab = item.getAttribute('data-msw-tab');
            if (item.hidden) return;
            if (lockedTabs.has(tab)) {
                lockedTabs.delete(tab);
                activate(active === tab ? tabAfterUnlock(tab) : active);
            } else {
                var wasActive = active === tab;
                lockedTabs.add(tab);
                activate(tab);
                if (!respectDisclosureState && tab === 'distributor' && distributorDetails) distributorDetails.open = true;
                // Beim normalen Doppelklick hat der erste Klick die Diagnose
                // schon geoeffnet. Nur bei direktem Doppelklick nachholen.
                if (tab === 'diagnosis' && !wasActive) {
                    if (!respectDisclosureState && debugDetails) debugDetails.open = true;
                    if (!respectDisclosureState && statisticsDetails) statisticsDetails.open = true;
                    refreshStatistics();
                }
            }
        });
    });
    if (allLockButton) {
        allLockButton.addEventListener('click',function () { toggleAllTabLocks(); });
    }
    if (allDisclosureButton) {
        allDisclosureButton.addEventListener('click',toggleAllDisclosures);
        disclosureSections().forEach(function (section) {
            section.addEventListener('toggle',syncAllDisclosures);
        });
        syncAllDisclosures();
    }
    root.addEventListener('click', function () {
        // showedit/editall/closeall bleiben unveraendert. Ihre Darstellung danach abgleichen.
        if (formReady) window.setTimeout(refreshActionCards,0);
    });
    root.addEventListener('change', function (event) {
        if (formReady && event.target.matches("select[name^='idreihe']")) refreshActionCards();
    });
    // Gespeicherte Formwerte statt bloss angeklickter Bedienelemente vergleichen.
    var dirtyButton = root.querySelector('#msw-header-dirty');
    var dirtyBaselines = Object.create(null);
    var trackedKeys = ['trigger-0','trigger-1','trigger-3','distributor','devices'];
    var manualEventEdited = false;
    // Nur bei Änderungen oder bestätigter Sperre prüfen. Kein Schreibversuch im Hintergrund.
    let lockTimer,lockPending=false,lockCode='',lockDirty=false,lockEpoch=0;
    const lockHint=document.createElement('div');
    lockHint.setAttribute('role','status');
    lockHint.hidden=true;
    lockHint.style.cssText='padding:8px 12px;margin:6px 0;border-left:4px solid #bd7900;white-space:normal;overflow-wrap:anywhere';
    if(dirtyButton)(dirtyButton.closest('header')||dirtyButton.parentElement).after(lockHint);
    else root.prepend(lockHint);
    function showSaveLock(code){
        const old=lockCode;
        lockCode=code;
        const text=code?MSwitch_Diag_BlockText(code):MSwitch_Trigger_Text('js_save_unlocked','Speichern wieder möglich. Bitte jetzt speichern.');
        if(code||old){
            lockHint.hidden=false;
            lockHint.textContent=text;
            lockHint.style.borderLeftColor=code?'#bd7900':'#358045';
            for(const id of ['msw-trigger-save-status','msw-branch-save-status','msw-trigger-blocked-status','msw-section-status','msw-save-lock-note']){
                const el=document.getElementById(id);
                if(el&&old&&(el.textContent===old||el.textContent===MSwitch_Diag_BlockText(old)))el.textContent=text;
            }
            if(old&&!code)MSwitch_UI_Feedback('msw-save-lock-note',text,'success',8000);
        }
    }
    function planSaveLock(ms){
        clearTimeout(lockTimer);
        if(root.isConnected&&!document.hidden&&(lockDirty||lockCode))lockTimer=setTimeout(readSaveLock,ms);
    }
    async function readSaveLock(){
        if(lockPending||!root.isConnected||document.hidden)return;
        lockPending=true;
        const epoch=lockEpoch;
        const ctrl=new AbortController(),timeout=setTimeout(()=>ctrl.abort(),8000);
        try{
            const body=new URLSearchParams({cmd:'get '+root.getAttribute('data-msw-device')+' mswSaveLock',XHR:'1'});
            const r=await window.MSwitchTransport.request(location.pathname,{method:'POST',body,signal:ctrl.signal});
            const code=(await r.text()).trim();
            if(r.ok&&root.isConnected&&epoch===lockEpoch&&(lockDirty||lockCode)&&(code==='MSW_SAVE_FREE'||MSwitch_Diag_BlockText(code))){
                showSaveLock(code==='MSW_SAVE_FREE'?'':code);
            }
        }catch(e){ /* Ein Verbindungsfehler hebt keine Sperre auf. */ }
        finally{clearTimeout(timeout);lockPending=false;planSaveLock(lockCode?3000:12000)}
    }
    mswListen(window,'mswSaveLocked',function(e){
        ++lockEpoch;showSaveLock(e.detail);planSaveLock(2500);
    });
    mswListen(document,'visibilitychange',()=>planSaveLock(50));
    mswAbort.signal.addEventListener('abort',()=>clearTimeout(lockTimer),{once:true});

    var dirtyReady = false, dirtyTimer = null, navigationSave = null;
    function dirtySnapshot(key) {
        if (key === 'trigger-1') {
            var manual = root.querySelector('#add_event');
            return JSON.stringify(manualEventEdited && manual ? manual.value : '');
        }
        if (key === 'devices') {
            var list = root.querySelector('#affected_third_devices');
            return JSON.stringify(list ? Array.from(list.options).map(function (option) { return option.value; }) : []);
        }
        var selectors = {
            'trigger-0':'#trigdevnew,#triggerwhite,#timeon,#timeoff,#timeononly,#timeoffonly,#timeonoffonly,#triggercondition',
            'trigger-3':'#trigon,#trigoff,#trigcmdon,#trigcmdoff',
            distributor:'#Distributor select[id^="ideventNR"],#Distributor select[id^="ideventID"],#Distributor select[id^="ideventCMD"]'
        };
        return JSON.stringify(Array.from(root.querySelectorAll(selectors[key])).map(function (field) { return [field.id,field.value]; }));
    }
    function dirtyGroups() {
        if (!dirtyReady) return [];
        var groups = trackedKeys.filter(function (key) { return dirtySnapshot(key) !== dirtyBaselines[key]; });
        if (Array.from(root.querySelectorAll('.msw-modern-actions input[id$="-SAVE"]')).some(function (base) {
            return typeof base.mswLiveSnapshot === 'function' && base.mswLiveSnapshot() !== base.mswLiveBaseline;
        })) groups.push('branches');
        return groups;
    }
    function updateDirtyHeader() {
        dirtyTimer = null;
        if (!dirtyReady) return;
        var groups = dirtyGroups();
        if (dirtyButton) dirtyButton.hidden = !groups.length;
        if(lockDirty!==!!groups.length){
            lockDirty=!!groups.length;
            if(!lockDirty&&!lockCode)lockHint.hidden=true;
            planSaveLock(100);
        }
        edited.trigger = groups.some(function (key) { return key.indexOf('trigger-') === 0; });
        edited.distributor = groups.includes('distributor');
        edited.actions = groups.includes('devices') || groups.includes('branches');
        tabs.forEach(function (item) {
            var changed = !!edited[item.getAttribute('data-msw-tab')];
            if (changed && !item.hasAttribute('data-msw-edited')) {
                item.setAttribute('data-msw-edited','');
                item.appendChild(document.createTextNode(' *'));
            } else if (!changed && item.hasAttribute('data-msw-edited')) {
                item.removeAttribute('data-msw-edited');
                var last = item.lastChild;
                if (last && last.nodeType === 3 && last.textContent === ' *') last.remove();
            }
        });
        var status = root.querySelector('.msw-modern-dirty[data-msw-edited]');
        if (status) status.textContent = groups.includes('branches') ? (texts.branch_unsaved || 'Unsaved changes') : '';
    }
    function queueDirtyCheck() {
        if (!dirtyReady || dirtyTimer !== null) return;
        dirtyTimer = window.setTimeout(updateDirtyHeader,0);
    }
    mswExports.MSwitch_Modern_DirtySaved=window.MSwitch_Modern_DirtySaved= function (keys) {
        if (!dirtyReady) return;
        keys.forEach(function (key) {
            if (key === 'trigger-1') manualEventEdited = false;
            if (trackedKeys.includes(key)) dirtyBaselines[key] = dirtySnapshot(key);
        });
        queueDirtyCheck();
    };
    // Eigener, lokalisierter Hinweis fuer Linknavigation und alte Speicheraufrufe.
    // Bei Schliessen/Neuladen bleibt der native beforeunload-Dialog unveraendert.
    async function confirmDirtyNavigation(savedKey) {
        var pending = dirtyGroups().some(function (key) { return key !== savedKey; });
        if (!pending) return true;
        var message = texts.leave_unsaved_confirm;
        if (!message || message === '[leave_unsaved_confirm]') {
            message = 'There are changed, unsaved data. Leave this page? Unsaved changes will be lost.';
        }
        return MSwitch_Dialog.ask(message,{titleKey:'dialog_leave',actionKey:'dialog_leave_action',tone:'danger'});
    }
    function markNavigation(savedKey) {
        var marker = {key:savedKey,confirmed:true,groups:dirtyGroups()};
        navigationSave = marker;
        window.setTimeout(function () { if (navigationSave === marker) navigationSave = null; },1500);
        return marker;
    }
    mswExports.MSwitch_Modern_PrepareNavigationSave=window.MSwitch_Modern_PrepareNavigationSave= async function (key) {
        if (!(await confirmDirtyNavigation(key))) return false;
        markNavigation(key);
        return true;
    };
    mswListen(document,'click',async function (event) {
        if (!event.isTrusted || event.defaultPrevented || event.button !== 0 ||
            event.ctrlKey || event.metaKey || event.shiftKey || event.altKey || !dirtyGroups().length) return;
        var anchor = event.target && event.target.closest ? event.target.closest('a[href]') : null;
        if (!anchor || anchor.hasAttribute('download') || (anchor.getAttribute('href') || '').trim().startsWith('#')) return;
        var target = anchor.getAttribute('target') || '';
        if (target && target.toLowerCase() !== '_self') return;
        var url;
        try { url = new URL(anchor.href,window.location.href); } catch (ignore) { return; }
        if (!['http:','https:'].includes(url.protocol)) return;
        var here = new URL(window.location.href);
        if (url.origin === here.origin && url.pathname === here.pathname &&
            url.search === here.search && url.hash && url.hash !== here.hash) return;
        // Erst den echten Klick anhalten, dann nach ausdruecklicher Freigabe den Link neu ausloesen.
        event.preventDefault();
        event.stopImmediatePropagation();
        if (!(await confirmDirtyNavigation(null)) || !root.isConnected || !anchor.isConnected || anchor.href!==url.href) return;
        markNavigation(null);
        anchor.click();
    },true);
    function noteEdit(event) {
        if (event.type === 'input' && event.isTrusted && event.target.id === 'add_event') manualEventEdited = true;
        queueDirtyCheck();
    }
    mswListen(document,'input',noteEdit,true);
    mswListen(document,'change',noteEdit,true);
    mswListen(document,'click',queueDirtyCheck,true);
    mswListen(document,'focusout',queueDirtyCheck,true);
    mswListen(window,'beforeunload',function (event) {
        var saving = navigationSave;
        navigationSave = null;
        if (saving && saving.confirmed && dirtyGroups().every(function (key) { return saving.groups.includes(key); })) return;
        if (!dirtyGroups().some(function (key) { return !saving || key !== saving.key; })) return;
        event.preventDefault();
        event.returnValue = '';
    });
    if (dirtyButton) dirtyButton.addEventListener('click',function () {
        if(lockCode)MSwitch_UI_Feedback('msw-save-lock-note',MSwitch_Diag_BlockText(lockCode),'warning',10000);
        planSaveLock(0);
        var groups = new Set(dirtyGroups());
        if (!groups.size) { updateDirtyHeader(); return; }
        var sections = disclosureSections();
        var changed = sections.filter(function (section) {
            return groups.has(section.getAttribute('data-msw-view-key'));
        });
        if (!changed.length) return;
        // Alle betroffenen Hauptreiter gleichzeitig sichtbar machen. Alte Sperren
        // ersetzen, damit ausschliesslich geaenderte Bereiche aufgeklappt bleiben.
        var changedTabs = Array.from(new Set(changed.map(function (section) {
            var panel = section.closest('[data-msw-panel]');
            return panel && panel.getAttribute('data-msw-panel');
        }).filter(Boolean)));
        respectDisclosureState = true;
        lockedTabs.clear();
        changedTabs.slice(1).forEach(function (tab) { lockedTabs.add(tab); });
        activate(changedTabs[0]);
        sections.forEach(function (section) {
            section.open = groups.has(section.getAttribute('data-msw-view-key'));
        });
        // Unabhaengig vom bisherigen ID-Filter alle geaenderten Befehlszweige
        // ermitteln und nur deren Editoren oeffnen. Keine Speicherung ausloesen.
        var rows = actions().map(function (row) {
            var base = row.querySelector('input[id$="-SAVE"]');
            return {row:row, editor:branchEditor(row), changed:groups.has('branches') &&
                !!base && typeof base.mswLiveSnapshot === 'function' && base.mswLiveSnapshot() !== base.mswLiveBaseline};
        });
        var all = root.querySelector('#mswitch-id-filter [data-filter-id="all"]');
        if (all && !all.disabled && rows.some(function (entry) {
            return entry.changed && entry.row.getClientRects().length === 0;
        })) all.click();
        rows.forEach(function (entry) {
            if (entry.editor && entry.editor.expanded !== entry.changed && !entry.editor.button.disabled) {
                entry.editor.button.click();
            }
        });
        refreshActionCards();
        syncAllDisclosures();
        var firstBranch = rows.find(function (entry) { return entry.changed; });
        var first = changed[0].getAttribute('data-msw-view-key') === 'branches' && firstBranch ? firstBranch.row : changed[0];
        first.scrollIntoView({block:'nearest'});
    });
    var branchObserver;
    function observeBranches() {
        if (branchObserver) branchObserver.disconnect();
        var branchArea = root.querySelector('.msw-modern-actions');
        if (branchArea && typeof MutationObserver !== 'undefined') {
            branchObserver = new MutationObserver(function (records) {
                if (records.some(function (record) {
                    return record.target.matches('tr[name$="-EDIT"],input.msw-branch-edit-proxy');
                })) refreshActionCards();
            });
            branchObserver.observe(branchArea,{subtree:true,attributes:true,attributeFilter:['style','hidden','disabled']});
        }
    }
    // MSW_SECTION_AJAX: Nur gespeicherte Abschnitte ersetzen, keine globale
    // Initialisierung und keine Veraenderung von Eventmonitor, Tabs oder Fremdeingaben.
    mswExports.MSwitch_Modern_DirtyGroups=window.MSwitch_Modern_DirtyGroups= dirtyGroups;
    mswExports.MSwitch_Modern_RefreshSavedPanels=window.MSwitch_Modern_RefreshSavedPanels= function (fresh, kind) {
        if (!fresh || fresh.getAttribute('data-msw-device') !== viewDevice) throw new Error('MSwitch detail mismatch');
        function detail(container,key) { return container.querySelector('details[data-msw-view-key="'+key+'"]'); }
        var keys = kind === 'devices' ? ['branches','distributor'] : [kind];
        var pairs = [];
        keys.forEach(function (key) {
            var old = detail(root,key), next = detail(fresh,key);
            if (!old && !next && key === 'distributor') return;
            if (!old || !next) throw new Error('Section missing: '+key);
            pairs.push({key:key,old:old,next:next});
        });
        var devices = kind === 'devices' ? detail(root,'devices') : null;
        var nextDevices = kind === 'devices' ? detail(fresh,'devices') : null;
        if (kind === 'devices' && (!devices || !nextDevices)) throw new Error('Device selection missing');
        var branchStates = kind === 'devices' ? actions().map(branchEditor).filter(Boolean).filter(function (b) {return b.expanded;}).map(function (b) {return b.key;}) : [];
        // Neue Knoten vor dem Einsetzen importieren und keine Skripte aus der Antwort ausfuehren.
        pairs.forEach(function (pair) {
            pair.nodes = Array.from(pair.next.childNodes).map(function (node) {return document.importNode(node,true);});
            pair.nodes.forEach(function (node) { if (node.querySelectorAll) node.querySelectorAll('script').forEach(function (script) {script.remove();}); });
            pair.nodes = pair.nodes.filter(function (node) {return node.nodeName !== 'SCRIPT';});
        });
        if (kind === 'devices') {
            if (branchObserver) branchObserver.disconnect();
            actions().forEach(function (row) { if (row.mswCleanup) row.mswCleanup(); });
        }
        pairs.forEach(function (pair) {
            pair.old.replaceChildren.apply(pair.old,pair.nodes);
            pair.old.setAttribute('data-msw-configured',pair.next.getAttribute('data-msw-configured'));
        });
        if (devices) {
            devices.setAttribute('data-msw-configured',nextDevices.getAttribute('data-msw-configured'));
            devices.querySelector('summary').replaceWith(document.importNode(nextDevices.querySelector('summary'),true));
            // Die bereits bestaetigte Auswahl und den Filter der Geraeteverwaltung erhalten.
            ALLDEVICESSELECTED = Array.from(root.querySelector('#affected_third_devices').options).map(function (option) {return option.value;}).filter(Boolean);
            MSwitch_Init_RefreshedBranches();
            if (window.MSwitch_Modern_RefreshIDFilter) window.MSwitch_Modern_RefreshIDFilter();
            refreshActionCards();
            // Offene Editoren nur fuer weiterhin vorhandene Zweige wiederherstellen.
            actions().forEach(function (row) {
                var branch = branchEditor(row);
                if (branch && !branch.button.disabled && branchStates.includes(branch.key) !== branch.expanded) {
                    if (branch.expanded) hideedit(branch.key.slice(0,-5));
                    else showedit(branch.key.slice(0,-5));
                }
            });
            refreshActionCards();
            observeBranches();
        }
        if (kind === 'distributor' || kind === 'devices') {
            distributorDetails = detail(root,'distributor');
            DISTRIBUTLINES = Array.from(root.querySelectorAll('#Distributor select[id^="ideventNR"]')).reduce(function (max,element) {
                var n = Number(element.id.slice('ideventNR'.length));
                return Number.isInteger(n) ? Math.max(max,n+1) : max;
            },0);
            observeTriggerDistributor();
        }
        if (kind === 'trigger-3') {
            MSwitch_Trigger_BindDetails(root);
            var oldWarnings = root.querySelector('#msw-trigger-notices'), nextWarnings = fresh.querySelector('#msw-trigger-notices');
            if (oldWarnings && nextWarnings) oldWarnings.replaceWith(document.importNode(nextWarnings,true));
            // Testevent-Auswahl aktualisieren, dabei die aktuelle Auswahl erhalten.
            root.querySelectorAll('.msw-modern-actions select[id^="checkon"],.msw-modern-actions select[id^="checkoff"]').forEach(function (select) {
                var next = Array.from(fresh.querySelectorAll('.msw-modern-actions select[id^="checkon"],.msw-modern-actions select[id^="checkoff"]')).find(function (entry) {return entry.id === select.id;});
                if (!next) return;
                var value = select.value, old = select.options[select.selectedIndex];
                var options = Array.from(next.options).map(function (option) {return document.importNode(option,true);});
                if (old && !options.some(function (option) {return option.value === value;})) options.unshift(document.importNode(old,true));
                select.replaceChildren.apply(select,options);
                if (old) select.value = value;
            });
        }
        window.MSwitch_UndoReplace(root,fresh);
        root.setAttribute('data-msw-saved-config',fresh.getAttribute('data-msw-saved-config'));
        MSwitch_Trigger_UpdateDependencyBaseline(kind);
        window.MSwitch_Modern_DirtySaved(kind === 'devices' ? ['devices','distributor'] : [kind]);
        enrich();
        syncAllDisclosures();
        saveIntent = null;
        syncHeaderIssues();
    };

    // Undo/Redo: serverseitigen Stand der Editoren einsetzen, Diagnose/Monitor und Tabs bleiben erhalten.
    mswExports.MSwitch_Modern_RefreshUndoPanels=window.MSwitch_Modern_RefreshUndoPanels=function(fresh){
        if(!fresh||fresh.dataset.mswDevice!==viewDevice)throw Error('Gerät stimmt nicht überein');
        const keys=['trigger-0','trigger-1','distributor','trigger-3','devices','branches'];
        const find=(r,k)=>r.querySelector('details[data-msw-view-key="'+k+'"]');
        const state=new Map(keys.map(k=>[k,find(root,k)?.open]));
        const expanded=actions().map(branchEditor).filter(b=>b&&b.expanded).map(b=>b.key);
        const oldMonitor=root.querySelector('#eventmonitor'),monitoring=!!oldMonitor?.checked,paused=mswEventMonitorPaused;
        const priorEvents=monitoring&&Array.isArray(events)?events.slice():[];
        const initialSource=DEVICETOTRIGGERSELECT;
        // JSON-Daten aus dem serverseitigen Script lesen, niemals Script ausführen.
        function data(name){
            const pattern=new RegExp('^var[ ]+'+name+'[ ]*=');
            for(const script of fresh.ownerDocument.scripts){for(const row of script.textContent.split(String.fromCharCode(10))){const line=row.trim();if(pattern.test(line)&&line.endsWith(';'))return JSON.parse(line.slice(line.indexOf('=')+1,-1));}}
            throw Error('Ansichtsdaten fehlen: '+name);
        }
        const src=data('DEVICETOTRIGGERSELECT'),selected=data('ALLDEVICESSELECTED'),
            devs=data('ALLDEVICES'),aliases=data('ALLDEVICESALIAS'),types=data('ALLDEVICESTYPE'),
            triggerDevs=data('ALLDEVICESTOTRIGGER'),triggerLabels=data('ALLDEVICESTOTRIGGERZUSATZ');
        const newPanels=keys.map(k=>{const detail=find(fresh,k);if(!detail)return null;const p=document.importNode(detail.closest('[data-msw-panel]'),true);
            p.querySelectorAll('script').forEach(x=>x.remove());const d=find(p,k);if(state.get(k)!==undefined)d.open=state.get(k);return {p,d};}).filter(Boolean);
        if(!newPanels.length||!find(fresh,'branches'))throw Error('Konfigurationsbereiche fehlen');
        const oldUndo=root.querySelector('.msw-header-undo'),nextUndo=fresh.querySelector('.msw-header-undo');
        if(!oldUndo||!nextUndo)throw Error('Undo-Anzeige fehlt');
        const anchor=root.querySelector('#msw-trigger-notices'),nextAnchor=fresh.querySelector('#msw-trigger-notices');
        if(!anchor||!nextAnchor)throw Error('Auslöserbereich fehlt');
        if(branchObserver)branchObserver.disconnect();
        if(triggerDistributorObserver)triggerDistributorObserver.disconnect();
        actions().forEach(row=>{if(row.mswCleanup)row.mswCleanup()});
        keys.forEach(k=>find(root,k)?.closest('[data-msw-panel]')?.remove());
        anchor.replaceChildren(...Array.from(nextAnchor.childNodes).map(n=>document.importNode(n,true)));
        let last=anchor;
        newPanels.forEach(({p,d})=>{last.after(p);last=p;d.addEventListener('toggle',syncAllDisclosures)});
        function options(id,values,labels,wanted){const sel=root.querySelector('#'+id);if(!sel)return;sel.replaceChildren(...values.filter(Boolean).map(v=>{const i=values.indexOf(v);return new Option(labels?.[i]||v,v)}));if(wanted!==undefined)sel.value=wanted;}
        t=$('#MSwitchWebTR');DEVICETOTRIGGERSELECT=src;TRIGGERDEVICEHTML=src;ALLDEVICESSELECTED=selected;ALLDEVICES=devs;ALLDEVICESALIAS=aliases;ALLDEVICESALIAS.unshift('');ALLDEVICESTYPE=types;ALLDEVICESTOTRIGGER=triggerDevs;ALLDEVICESTOTRIGGERZUSATZ=triggerLabels;
        options('trigdevnew',triggerDevs,triggerLabels,src);options('affected_third_devices',selected);
        options('affected_second_devices',devs,devs.map((v,i)=>ALLDEVICESALIAS[i]?v+' (a:'+ALLDEVICESALIAS[i]+')':v));
        options('modtype',['.*',...new Set(types.filter(Boolean))]);
        distributorDetails=find(root,'distributor');DISTRIBUTLINES=Array.from(root.querySelectorAll('#Distributor select[id^="ideventNR"]')).reduce((n,e)=>Math.max(n,Number(e.id.slice(9))+1||0),0);
        panels=Array.from(root.querySelectorAll('[data-msw-panel]'));
        tabs.forEach(item=>{const name=item.dataset.mswTab;item.hidden=!panels.some(p=>p.dataset.mswPanel===name);if(item.hidden)lockedTabs.delete(name)});
        root.setAttribute('data-msw-saved-config',fresh.getAttribute('data-msw-saved-config'));
        root.dataset.mswEditState=fresh.dataset.mswEditState;
        root.setAttribute('data-msw-runtime',fresh.getAttribute('data-msw-runtime'));
        // Native FHEMWEB-Tabellen enthalten die aktuellen serverseitigen Readings/Attribute.
        // Nur deren Inhalt erneuern, keinen Seitenscriptcode ausführen.
        for(const selector of ['.makeTable.internals','.makeTable.readings','.makeTable.attributes']){
            const old=document.querySelector(selector),next=fresh.ownerDocument.querySelector(selector);
            if(!old||!next)continue;
            const copy=document.importNode(next,true);copy.querySelectorAll('script').forEach(n=>n.remove());
            old.replaceWith(copy);if(typeof FW_replaceWidgets==='function')FW_replaceWidgets($(copy));
        }
        ['.msw-modern-sub'].forEach(sel=>{const old=root.querySelector(sel),next=fresh.querySelector(sel);if(old&&next)old.replaceChildren(...Array.from(next.childNodes).map(n=>document.importNode(n,true)))});
        if(typeof FW_replaceWidgets==='function')newPanels.forEach(({p})=>FW_replaceWidgets($(p)));MSwitch_Init_RefreshedBranches();if(window.MSwitch_Modern_RefreshIDFilter)window.MSwitch_Modern_RefreshIDFilter();
        refreshActionCards();actions().forEach(row=>{const b=branchEditor(row);if(b&&!b.button.disabled&&expanded.includes(b.key)!==b.expanded){if(b.expanded)hideedit(b.key.slice(0,-5));else showedit(b.key.slice(0,-5))}});
        refreshActionCards();observeBranches();observeTriggerDistributor();MSwitch_Trigger_Bind();
        const monitor=root.querySelector('#eventmonitor');if(monitor){monitor.checked=monitoring;MSwitch_EventMonitor_Set(monitor,src===initialSource?priorEvents:[],paused)}
        MSwitch_EventSave_Sync(MSwitch_EventSave_State(fresh.ownerDocument));
        window.MSwitch_UndoReplace(root,fresh);
        window.MSwitch_Modern_DirtySaved(trackedKeys);enrich();syncAllDisclosures();saveIntent=null;syncHeaderIssues();
        activate(availableTabs().includes(active)?active:availableTabs()[0]);if(MSwitch_EventSave_State(document)==='on')MSwitch_LiveEventSchedule();
    };

    function focusResourceSetting(){
        const url=new URL(location.href),target=url.searchParams.get('mswResource');
        if(url.searchParams.get('detail')!==viewDevice || !/^(events|timer[0-5])$/.test(target))return;
        const events=target==='events';
        const id=events?'eventsave':['','timeon','timeoff','timeononly','timeoffonly','timeonoffonly'][Number(target.slice(-1))];
        const panel=root.querySelector('[data-msw-view-key="trigger-0"]');
        const heading=panel?.querySelector('.msw-trig-hint')?.closest('tr')||panel?.querySelector('summary');
        const field=(id && root.querySelector('[data-msw-panel="trigger"] #'+id))||(!events && heading);
        if(!field)return;
        url.searchParams.delete('mswResource');
        history.replaceState(history.state,'',url.href);
        activate('trigger');
        for(let node=field.parentElement;node&&node!==root;node=node.parentElement){
            if(node.tagName==='DETAILS')node.open=true;
        }
        syncAllDisclosures();
        const focus=!events && (!field.getClientRects().length||getComputedStyle(field).visibility!=='visible')?heading:field;
        if(focus)highlightResource(focus,focus.closest('.msw-evt-check,.msw-trig-field')||focus);
    }
    // Erst nach MSwitch_Web.js/teststart die gemeinsamen Formularfelder auswerten.
    mswExports.MSwitch_Modern_Init=window.MSwitch_Modern_Init= function () {
        applyFhemTheme();
        formReady = true;
        enrich();
        if (!dirtyReady) {
            trackedKeys.forEach(function (key) { dirtyBaselines[key] = dirtySnapshot(key); });
            dirtyReady = true;
        }
        queueDirtyCheck();
        if (!viewInitialized) {
            viewInitialized = true;
            restoreViewState(savedView);
            focusResourceSetting();
            if(jump7)focusJumpLog();
            savedView = null;
        }
        syncAllDisclosures();
        observeBranches();
        // Neue Event-Verteiler aus rawcode werden weiterhin vom alten JS erzeugt.
        observeTriggerDistributor();
    };
    if(jump7) {
        activate('diagnosis');
        mswListen(window,'pageshow',function(){if(active==='diagnosis')focusJumpLog();});
    }
    var issueButton = root.querySelector('#msw-header-issues'), issueIndex = 0, issueMark, issueTimer;
    function syncHeaderIssues() {
        if (!issueButton) return [];
        var items = Array.from(root.querySelectorAll('[data-msw-panel] .msw-missing'));
        issueButton.hidden = !items.length;
        if (!items.length) { issueIndex = 0; return items; }
        issueIndex %= items.length;
        var trigger = items[issueIndex].classList.contains('msw-missing-trigger');
        var de = issueButton.dataset.de === '1';
        issueButton.querySelector('strong').textContent = trigger ? (de?'Auslöser fehlt':'Missing trigger') : (de?'Zielgerät fehlt':'Missing target');
        issueButton.querySelector('small').textContent = (trigger ? (de?'Zum Auslöser':'Show trigger') : (de?'Zum Zweig':'Show branch')) +
            (items.length > 1 ? ' · '+(issueIndex+1)+'/'+items.length : '');
        return items;
    }
    function jumpToIssue() {
        var items = syncHeaderIssues(), mark = items[issueIndex];
        if (!mark) return;
        activate(mark.closest('[data-msw-panel]').getAttribute('data-msw-panel'));
        for (var el = mark.parentElement; el && el !== root; el = el.parentElement)
            if (el.tagName === 'DETAILS') el.open = true;
        var all = root.querySelector('#mswitch-id-filter [data-filter-id="all"]');
        if (all && !mark.classList.contains('msw-missing-trigger') && !mark.getClientRects().length && !all.disabled) all.click();
        syncAllDisclosures();
        clearTimeout(issueTimer);
        if (issueMark) issueMark.classList.remove('msw-issue-focus');
        issueMark = mark;
        mark.classList.add('msw-issue-focus');
        mark.tabIndex = -1;
        requestAnimationFrame(function(){
            if (!mark.isConnected || issueMark !== mark) return;
            mark.focus({preventScroll:true});
            mark.scrollIntoView({block:'center',behavior:window.matchMedia('(prefers-reduced-motion: reduce)').matches?'instant':'smooth'});
        });
        issueTimer = setTimeout(function(){mark.classList.remove('msw-issue-focus');issueMark=null;},3000);
        issueIndex++;
        syncHeaderIssues();
    }
    if (issueButton) mswListen(issueButton,'click',jumpToIssue);
    syncHeaderIssues();
    // Auch vor dem Laden des bestehenden Scripts bleiben die Tabs bedienbar.
    enrich();
    })(...node.mswBootArgs);
};
