// カンバンボード（boards#show）。カードを別の列に移すと、チケットのステータスを保存する。
// ドラッグのほか、カード内のセレクトボックスでも移動できる（キーボード操作用）。
//= require sortable

(function() {
  'use strict';

  function csrfToken() {
    var meta = document.querySelector('meta[name="csrf-token"]');
    return meta ? meta.content : '';
  }

  function initBoard(board) {
    var message = board.querySelector('[data-board-message]');
    var lists = Array.prototype.slice.call(board.querySelectorAll('[data-board-list]'));

    function listFor(optionId) {
      return lists.filter(function(list) { return list.dataset.optionId === optionId; })[0];
    }

    function refresh() {
      lists.forEach(function(list) {
        var column = list.closest('[data-board-column]');
        column.querySelector('[data-board-count]').textContent = list.children.length;
      });
    }

    function showMessage(text, isError) {
      message.textContent = text;
      message.classList.toggle('board-message-error', isError);
    }

    // サーバー側と同じ並び（期日の早い順、期日なしは先頭、同じなら ID 順）になる位置に入れる
    function insertInOrder(card, list) {
      function isAfter(other) {
        if (other.dataset.dueOn !== card.dataset.dueOn) { return other.dataset.dueOn > card.dataset.dueOn; }
        return Number(other.dataset.ticketId) > Number(card.dataset.ticketId);
      }
      var next = Array.prototype.filter.call(list.children, function(other) {
        return other !== card && isAfter(other);
      })[0];
      list.insertBefore(card, next || null);
    }

    function place(card, list) {
      insertInOrder(card, list);
      card.querySelector('[data-board-select]').value = list.dataset.optionId;
      refresh();
    }

    function move(card, from, to) {
      var select = card.querySelector('[data-board-select]');
      place(card, to);
      card.classList.add('board-card-saving');
      select.disabled = true;
      showMessage('', false);

      fetch(card.dataset.url, {
        method: 'PATCH',
        credentials: 'same-origin',
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'X-CSRF-Token': csrfToken()
        },
        body: JSON.stringify({ option_id: to.dataset.optionId })
      }).then(function(response) {
        return response.json().catch(function() { return {}; }).then(function(body) {
          if (!response.ok) { throw new Error(body.error || board.dataset.errorMessage); }
          showMessage(body.message, false);
        });
      }).catch(function(error) {
        place(card, from);
        // 通信エラー（TypeError）の文言はブラウザ依存の英語なので、用意した文言に置き換える
        showMessage(error instanceof TypeError ? board.dataset.errorMessage : error.message, true);
      }).then(function() {
        card.classList.remove('board-card-saving');
        select.disabled = false;
      });
    }

    lists.forEach(function(list) {
      Sortable.create(list, {
        group: 'board',
        sort: false,
        draggable: '[data-board-card]',
        filter: '.board-card-saving, [data-board-select]',
        preventOnFilter: false,
        forceFallback: true,
        fallbackTolerance: 5,
        delay: 150,
        delayOnTouchOnly: true,
        animation: 150,
        ghostClass: 'board-card-ghost',
        onEnd: function(event) {
          if (event.from !== event.to) { move(event.item, event.from, event.to); }
        }
      });
    });

    board.addEventListener('change', function(event) {
      if (!event.target.matches('[data-board-select]')) { return; }
      var card = event.target.closest('[data-board-card]');
      move(card, card.parentNode, listFor(event.target.value));
      event.target.focus();
    });
  }

  document.addEventListener('DOMContentLoaded', function() {
    Array.prototype.forEach.call(document.querySelectorAll('[data-board]'), initBoard);
  });
})();
